
;; title: community-alert-coordinator
;; version: 1.0.0
;; summary: Community emergency alert and coordination system
;; description: Distribute disaster warnings to affected communities, manage evacuation protocols,
;; coordinate emergency supplies, track population safety, and ensure timely disaster response communications

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-data (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-insufficient-supplies (err u204))

;; Alert priority levels
(define-constant PRIORITY-LOW u1)
(define-constant PRIORITY-MEDIUM u2)
(define-constant PRIORITY-HIGH u3)
(define-constant PRIORITY-CRITICAL u4)

;; Evacuation status
(define-constant EVACUATION-NONE u0)
(define-constant EVACUATION-ADVISED u1)
(define-constant EVACUATION-MANDATORY u2)
(define-constant EVACUATION-COMPLETED u3)

;; Supply types
(define-constant SUPPLY-FOOD u1)
(define-constant SUPPLY-WATER u2)
(define-constant SUPPLY-MEDICAL u3)
(define-constant SUPPLY-SHELTER u4)
(define-constant SUPPLY-BLANKETS u5)

;; data vars
(define-data-var next-alert-id uint u1)
(define-data-var next-supply-request-id uint u1)
(define-data-var total-alerts-sent uint u0)
(define-data-var total-people-evacuated uint u0)

;; data maps
(define-map emergency-alerts
  uint
  {
    coordinator: principal,
    disaster-type: uint,
    affected-regions: (list 10 uint),
    priority-level: uint,
    message: (string-ascii 500),
    evacuation-status: uint,
    alert-time: uint,
    expiry-time: uint,
    acknowledgments: uint,
    is-active: bool
  }
)

(define-map evacuation-zones
  uint
  {
    zone-coordinator: principal,
    population-count: uint,
    evacuated-count: uint,
    evacuation-status: uint,
    safe-zones: (list 5 uint),
    last-updated: uint
  }
)

(define-map supply-requests
  uint
  {
    requester: principal,
    region-id: uint,
    supply-type: uint,
    quantity-requested: uint,
    quantity-fulfilled: uint,
    urgency-level: uint,
    request-time: uint,
    is-fulfilled: bool
  }
)

(define-map supply-inventory
  {region-id: uint, supply-type: uint}
  {
    available-quantity: uint,
    allocated-quantity: uint,
    last-restocked: uint,
    restock-threshold: uint
  }
)

(define-map population-safety
  {region-id: uint, timestamp: uint}
  {
    safe-count: uint,
    missing-count: uint,
    injured-count: uint,
    shelter-count: uint,
    reporter: principal
  }
)

(define-map authorized-coordinators principal bool)
(define-map community-responders principal uint)

;; public functions

;; Distribute emergency alert
(define-public (distribute-alert
    (disaster-type uint)
    (affected-regions (list 10 uint))
    (priority-level uint)
    (message (string-ascii 500))
    (evacuation-required uint)
    (duration uint)
  )
  (let
    (
      (alert-id (var-get next-alert-id))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (asserts! (default-to false (map-get? authorized-coordinators tx-sender)) err-unauthorized)
    (asserts! (and (<= priority-level u4) (>= priority-level u1)) err-invalid-data)
    (asserts! (and (<= evacuation-required u3) (>= evacuation-required u0)) err-invalid-data)
    
    (map-set emergency-alerts alert-id
      {
        coordinator: tx-sender,
        disaster-type: disaster-type,
        affected-regions: affected-regions,
        priority-level: priority-level,
        message: message,
        evacuation-status: evacuation-required,
        alert-time: current-time,
        expiry-time: (+ current-time duration),
        acknowledgments: u0,
        is-active: true
      }
    )
    (var-set next-alert-id (+ alert-id u1))
    (var-set total-alerts-sent (+ (var-get total-alerts-sent) u1))
    (ok alert-id)
  )
)

;; Coordinate emergency supplies
(define-public (coordinate-supplies
    (region-id uint)
    (supply-type uint)
    (quantity-needed uint)
    (urgency-level uint)
  )
  (let
    (
      (request-id (var-get next-supply-request-id))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
      (available (default-to u0 (get available-quantity (map-get? supply-inventory {region-id: region-id, supply-type: supply-type}))))
    )
    (asserts! (and (<= supply-type u5) (>= supply-type u1)) err-invalid-data)
    (asserts! (and (<= urgency-level u4) (>= urgency-level u1)) err-invalid-data)
    
    (map-set supply-requests request-id
      {
        requester: tx-sender,
        region-id: region-id,
        supply-type: supply-type,
        quantity-requested: quantity-needed,
        quantity-fulfilled: (if (<= quantity-needed available) quantity-needed available),
        urgency-level: urgency-level,
        request-time: current-time,
        is-fulfilled: (<= quantity-needed available)
      }
    )
    
    ;; Update inventory if supplies are allocated
    (if (<= quantity-needed available)
      (map-set supply-inventory {region-id: region-id, supply-type: supply-type}
        {
          available-quantity: (- available quantity-needed),
          allocated-quantity: (+ (default-to u0 (get allocated-quantity (map-get? supply-inventory {region-id: region-id, supply-type: supply-type}))) quantity-needed),
          last-restocked: (default-to u0 (get last-restocked (map-get? supply-inventory {region-id: region-id, supply-type: supply-type}))),
          restock-threshold: (default-to u10 (get restock-threshold (map-get? supply-inventory {region-id: region-id, supply-type: supply-type})))
        }
      )
      true
    )
    
    (var-set next-supply-request-id (+ request-id u1))
    (ok request-id)
  )
)

;; Update population safety status
(define-public (update-population-safety
    (region-id uint)
    (safe-count uint)
    (missing-count uint)
    (injured-count uint)
    (shelter-count uint)
  )
  (let
    (
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (asserts! (default-to false (map-get? authorized-coordinators tx-sender)) err-unauthorized)
    
    (map-set population-safety {region-id: region-id, timestamp: current-time}
      {
        safe-count: safe-count,
        missing-count: missing-count,
        injured-count: injured-count,
        shelter-count: shelter-count,
        reporter: tx-sender
      }
    )
    (ok true)
  )
)

;; Manage evacuation zone
(define-public (manage-evacuation-zone
    (zone-id uint)
    (population-count uint)
    (safe-zones (list 5 uint))
    (evacuation-status uint)
  )
  (let
    (
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (asserts! (default-to false (map-get? authorized-coordinators tx-sender)) err-unauthorized)
    (asserts! (and (<= evacuation-status u3) (>= evacuation-status u0)) err-invalid-data)
    
    (map-set evacuation-zones zone-id
      {
        zone-coordinator: tx-sender,
        population-count: population-count,
        evacuated-count: u0,
        evacuation-status: evacuation-status,
        safe-zones: safe-zones,
        last-updated: current-time
      }
    )
    (ok true)
  )
)

;; Acknowledge alert receipt
(define-public (acknowledge-alert (alert-id uint))
  (let
    (
      (alert (unwrap! (map-get? emergency-alerts alert-id) err-not-found))
    )
    (asserts! (get is-active alert) err-invalid-data)
    
    (map-set emergency-alerts alert-id
      (merge alert {
        acknowledgments: (+ (get acknowledgments alert) u1)
      })
    )
    (ok true)
  )
)

;; Authorize coordinator
(define-public (authorize-coordinator (coordinator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-coordinators coordinator true)
    (ok true)
  )
)

;; Restock supplies
(define-public (restock-supplies
    (region-id uint)
    (supply-type uint)
    (quantity uint)
  )
  (let
    (
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
      (current-available (default-to u0 (get available-quantity (map-get? supply-inventory {region-id: region-id, supply-type: supply-type}))))
    )
    (asserts! (default-to false (map-get? authorized-coordinators tx-sender)) err-unauthorized)
    
    (map-set supply-inventory {region-id: region-id, supply-type: supply-type}
      {
        available-quantity: (+ current-available quantity),
        allocated-quantity: (default-to u0 (get allocated-quantity (map-get? supply-inventory {region-id: region-id, supply-type: supply-type}))),
        last-restocked: current-time,
        restock-threshold: (default-to u10 (get restock-threshold (map-get? supply-inventory {region-id: region-id, supply-type: supply-type})))
      }
    )
    (ok true)
  )
)

;; read only functions

;; Get alert information
(define-read-only (get-alert-info (alert-id uint))
  (map-get? emergency-alerts alert-id)
)

;; Get evacuation zone status
(define-read-only (get-evacuation-zone-status (zone-id uint))
  (map-get? evacuation-zones zone-id)
)

;; Get supply request details
(define-read-only (get-supply-request (request-id uint))
  (map-get? supply-requests request-id)
)

;; Get supply inventory
(define-read-only (get-supply-inventory (region-id uint) (supply-type uint))
  (map-get? supply-inventory {region-id: region-id, supply-type: supply-type})
)

;; Get population safety status
(define-read-only (get-population-safety (region-id uint) (timestamp uint))
  (map-get? population-safety {region-id: region-id, timestamp: timestamp})
)

;; Check if coordinator is authorized
(define-read-only (is-authorized-coordinator (coordinator principal))
  (default-to false (map-get? authorized-coordinators coordinator))
)

;; Get system statistics
(define-read-only (get-system-statistics)
  {
    total-alerts-sent: (var-get total-alerts-sent),
    total-people-evacuated: (var-get total-people-evacuated),
    next-alert-id: (var-get next-alert-id),
    next-supply-request-id: (var-get next-supply-request-id)
  }
)

;; Calculate evacuation progress
(define-read-only (calculate-evacuation-progress (zone-id uint))
  (let
    (
      (zone (unwrap! (map-get? evacuation-zones zone-id) (err u0)))
    )
    (ok {
      zone-id: zone-id,
      progress-percentage: (if (> (get population-count zone) u0)
        (/ (* (get evacuated-count zone) u100) (get population-count zone))
        u0
      ),
      remaining: (- (get population-count zone) (get evacuated-count zone))
    })
  )
)

;; private functions

;; Calculate alert effectiveness
(define-private (calculate-alert-effectiveness (alert-id uint))
  (let
    (
      (alert (unwrap! (map-get? emergency-alerts alert-id) u0))
      (affected-population (fold + (get affected-regions alert) u0))
    )
    (if (> affected-population u0)
      (/ (* (get acknowledgments alert) u100) affected-population)
      u0
    )
  )
)

