;; Sustainable Event Coordinator
;; Manages eco-friendly event planning with vendor coordination, waste management, and carbon offset tracking

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-not-certified (err u105))
(define-constant err-insufficient-offset (err u106))

;; Certification levels
(define-constant cert-bronze u1)
(define-constant cert-silver u2)
(define-constant cert-gold u3)
(define-constant cert-platinum u4)

;; Event status
(define-constant status-planning u1)
(define-constant status-active u2)
(define-constant status-completed u3)
(define-constant status-cancelled u4)

;; Data Variables
(define-data-var event-count uint u0)
(define-data-var vendor-count uint u0)
(define-data-var total-carbon-offset uint u0)
(define-data-var total-waste-diverted uint u0)

;; Data Maps
(define-map events
  uint
  {
    organizer: principal,
    name: (string-ascii 100),
    location: (string-ascii 100),
    expected-attendees: uint,
    status: uint,
    sustainability-score: uint,
    carbon-footprint: uint,
    carbon-offset: uint,
    waste-generated: uint,
    waste-diverted: uint,
    certification-level: uint,
    created-at: uint
  }
)

(define-map vendors
  principal
  {
    name: (string-ascii 100),
    is-local: bool,
    certification-level: uint,
    total-events: uint,
    sustainability-rating: uint,
    specialties: (list 5 (string-ascii 30)),
    is-active: bool
  }
)

(define-map event-vendors
  { event-id: uint, vendor: principal }
  {
    role: (string-ascii 50),
    local-sourcing-pct: uint,
    waste-plan-submitted: bool
  }
)

(define-map waste-management-plans
  uint
  {
    recycling-target: uint,
    composting-target: uint,
    landfill-max: uint,
    actual-recycled: uint,
    actual-composted: uint,
    actual-landfill: uint
  }
)

(define-map carbon-offset-programs
  uint
  {
    program-name: (string-ascii 100),
    offset-per-credit: uint,
    credits-purchased: uint,
    verified: bool
  }
)

(define-map sustainability-goals
  uint
  {
    zero-waste-goal: bool,
    carbon-neutral-goal: bool,
    local-sourcing-target: uint,
    renewable-energy-target: uint,
    goals-met: bool
  }
)

;; Private Functions
(define-private (is-event-organizer (event-id uint) (user principal))
  (match (map-get? events event-id)
    event (is-eq (get organizer event) user)
    false
  )
)

(define-private (is-vendor (user principal))
  (is-some (map-get? vendors user))
)

(define-private (calculate-sustainability-score 
    (carbon-offset uint)
    (carbon-footprint uint)
    (waste-diverted uint)
    (waste-generated uint)
    (local-sourcing uint)
  )
  (let
    (
      (carbon-score (if (> carbon-footprint u0)
        (/ (* carbon-offset u100) carbon-footprint)
        u100
      ))
      (waste-score (if (> waste-generated u0)
        (/ (* waste-diverted u100) waste-generated)
        u100
      ))
    )
    (/ (+ carbon-score waste-score local-sourcing) u3)
  )
)

;; Public Functions - Vendor Management
(define-public (register-vendor
    (name (string-ascii 100))
    (is-local bool)
    (certification-level uint)
    (specialties (list 5 (string-ascii 30)))
  )
  (begin
    (asserts! (not (is-vendor tx-sender)) err-already-exists)
    (asserts! (and (>= certification-level u1) (<= certification-level u4)) err-invalid-status)
    
    (map-set vendors tx-sender {
      name: name,
      is-local: is-local,
      certification-level: certification-level,
      total-events: u0,
      sustainability-rating: u50,
      specialties: specialties,
      is-active: true
    })
    
    (var-set vendor-count (+ (var-get vendor-count) u1))
    (ok true)
  )
)

(define-public (update-vendor-certification (new-level uint))
  (let
    (
      (vendor-data (unwrap! (map-get? vendors tx-sender) err-not-found))
    )
    (asserts! (and (>= new-level u1) (<= new-level u4)) err-invalid-status)
    
    (map-set vendors tx-sender (merge vendor-data {
      certification-level: new-level
    }))
    
    (ok true)
  )
)

;; Public Functions - Event Management
(define-public (create-event
    (name (string-ascii 100))
    (location (string-ascii 100))
    (expected-attendees uint)
  )
  (let
    (
      (new-event-id (+ (var-get event-count) u1))
    )
    (map-set events new-event-id {
      organizer: tx-sender,
      name: name,
      location: location,
      expected-attendees: expected-attendees,
      status: status-planning,
      sustainability-score: u0,
      carbon-footprint: u0,
      carbon-offset: u0,
      waste-generated: u0,
      waste-diverted: u0,
      certification-level: u0,
      created-at: stacks-block-height
    })
    
    (var-set event-count new-event-id)
    (ok new-event-id)
  )
)

(define-public (add-vendor-to-event
    (event-id uint)
    (vendor principal)
    (role (string-ascii 50))
    (local-sourcing-pct uint)
  )
  (begin
    (asserts! (is-event-organizer event-id tx-sender) err-unauthorized)
    (asserts! (is-vendor vendor) err-not-found)
    (asserts! (<= local-sourcing-pct u100) (err u107))
    
    (map-set event-vendors { event-id: event-id, vendor: vendor } {
      role: role,
      local-sourcing-pct: local-sourcing-pct,
      waste-plan-submitted: false
    })
    
    ;; Update vendor event count
    (match (map-get? vendors vendor)
      vendor-data
      (map-set vendors vendor (merge vendor-data {
        total-events: (+ (get total-events vendor-data) u1)
      }))
      false
    )
    
    (ok true)
  )
)

;; Public Functions - Waste Management
(define-public (submit-waste-plan
    (event-id uint)
    (recycling-target uint)
    (composting-target uint)
    (landfill-max uint)
  )
  (begin
    (asserts! (is-event-organizer event-id tx-sender) err-unauthorized)
    (asserts! (<= (+ recycling-target composting-target landfill-max) u100) (err u108))
    
    (map-set waste-management-plans event-id {
      recycling-target: recycling-target,
      composting-target: composting-target,
      landfill-max: landfill-max,
      actual-recycled: u0,
      actual-composted: u0,
      actual-landfill: u0
    })
    
    (ok true)
  )
)

(define-public (report-waste-results
    (event-id uint)
    (actual-recycled uint)
    (actual-composted uint)
    (actual-landfill uint)
  )
  (let
    (
      (event-data (unwrap! (map-get? events event-id) err-not-found))
      (total-waste (+ actual-recycled actual-composted actual-landfill))
      (waste-diverted (+ actual-recycled actual-composted))
    )
    (asserts! (is-event-organizer event-id tx-sender) err-unauthorized)
    
    ;; Update waste plan
    (match (map-get? waste-management-plans event-id)
      plan
      (map-set waste-management-plans event-id (merge plan {
        actual-recycled: actual-recycled,
        actual-composted: actual-composted,
        actual-landfill: actual-landfill
      }))
      false
    )
    
    ;; Update event
    (map-set events event-id (merge event-data {
      waste-generated: total-waste,
      waste-diverted: waste-diverted
    }))
    
    (var-set total-waste-diverted (+ (var-get total-waste-diverted) waste-diverted))
    (ok true)
  )
)

;; Public Functions - Carbon Management
(define-public (calculate-carbon-footprint
    (event-id uint)
    (attendees uint)
    (energy-usage uint)
    (transportation uint)
  )
  (let
    (
      (event-data (unwrap! (map-get? events event-id) err-not-found))
      (footprint (+ energy-usage transportation (* attendees u5)))
    )
    (asserts! (is-event-organizer event-id tx-sender) err-unauthorized)
    
    (map-set events event-id (merge event-data {
      carbon-footprint: footprint
    }))
    
    (ok footprint)
  )
)

(define-public (purchase-carbon-offset
    (event-id uint)
    (credits uint)
    (program-name (string-ascii 100))
    (offset-per-credit uint)
  )
  (let
    (
      (event-data (unwrap! (map-get? events event-id) err-not-found))
      (total-offset (* credits offset-per-credit))
    )
    (asserts! (is-event-organizer event-id tx-sender) err-unauthorized)
    (asserts! (>= total-offset (get carbon-footprint event-data)) err-insufficient-offset)
    
    (map-set carbon-offset-programs event-id {
      program-name: program-name,
      offset-per-credit: offset-per-credit,
      credits-purchased: credits,
      verified: false
    })
    
    (map-set events event-id (merge event-data {
      carbon-offset: total-offset
    }))
    
    (var-set total-carbon-offset (+ (var-get total-carbon-offset) total-offset))
    (ok true)
  )
)

(define-public (verify-carbon-offset (event-id uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (match (map-get? carbon-offset-programs event-id)
      program
      (begin
        (map-set carbon-offset-programs event-id (merge program { verified: true }))
        (ok true)
      )
      err-not-found
    )
  )
)

;; Public Functions - Sustainability Goals & Certification
(define-public (set-sustainability-goals
    (event-id uint)
    (zero-waste bool)
    (carbon-neutral bool)
    (local-sourcing-target uint)
    (renewable-energy-target uint)
  )
  (begin
    (asserts! (is-event-organizer event-id tx-sender) err-unauthorized)
    
    (map-set sustainability-goals event-id {
      zero-waste-goal: zero-waste,
      carbon-neutral-goal: carbon-neutral,
      local-sourcing-target: local-sourcing-target,
      renewable-energy-target: renewable-energy-target,
      goals-met: false
    })
    
    (ok true)
  )
)

(define-public (complete-event (event-id uint))
  (let
    (
      (event-data (unwrap! (map-get? events event-id) err-not-found))
      (waste-diverted-pct (if (> (get waste-generated event-data) u0)
        (/ (* (get waste-diverted event-data) u100) (get waste-generated event-data))
        u0
      ))
      (carbon-neutral (>= (get carbon-offset event-data) (get carbon-footprint event-data)))
      (sustainability-score (calculate-sustainability-score
        (get carbon-offset event-data)
        (get carbon-footprint event-data)
        (get waste-diverted event-data)
        (get waste-generated event-data)
        waste-diverted-pct
      ))
      (cert-level (if (>= sustainability-score u90)
        cert-platinum
        (if (>= sustainability-score u75)
          cert-gold
          (if (>= sustainability-score u60)
            cert-silver
            cert-bronze
          )
        )
      ))
    )
    (asserts! (is-event-organizer event-id tx-sender) err-unauthorized)
    
    (map-set events event-id (merge event-data {
      status: status-completed,
      sustainability-score: sustainability-score,
      certification-level: cert-level
    }))
    
    (ok cert-level)
  )
)

;; Read-Only Functions
(define-read-only (get-event (event-id uint))
  (map-get? events event-id)
)

(define-read-only (get-vendor (vendor principal))
  (map-get? vendors vendor)
)

(define-read-only (get-event-vendor (event-id uint) (vendor principal))
  (map-get? event-vendors { event-id: event-id, vendor: vendor })
)

(define-read-only (get-waste-plan (event-id uint))
  (map-get? waste-management-plans event-id)
)

(define-read-only (get-carbon-offset-program (event-id uint))
  (map-get? carbon-offset-programs event-id)
)

(define-read-only (get-sustainability-goals (event-id uint))
  (map-get? sustainability-goals event-id)
)

(define-read-only (get-total-events)
  (var-get event-count)
)

(define-read-only (get-total-vendors)
  (var-get vendor-count)
)

(define-read-only (get-total-carbon-offset)
  (var-get total-carbon-offset)
)

(define-read-only (get-total-waste-diverted)
  (var-get total-waste-diverted)
)

(define-read-only (get-contract-owner)
  contract-owner
)

;; title: sustainable-event-coordinator
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

