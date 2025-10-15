
;; title: disaster-prediction-engine
;; version: 1.0.0
;; summary: Disaster prediction and early warning system
;; description: Analyze satellite imagery and sensor data to predict natural disasters,
;; coordinate early warning alerts, track weather patterns, assess risk levels,
;; and provide real-time disaster forecasting

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-data (err u102))
(define-constant err-unauthorized (err u103))

;; Disaster types
(define-constant EARTHQUAKE u1)
(define-constant HURRICANE u2)
(define-constant FLOOD u3)
(define-constant WILDFIRE u4)
(define-constant TSUNAMI u5)
(define-constant TORNADO u6)

;; Risk levels
(define-constant RISK-LOW u1)
(define-constant RISK-MEDIUM u2)
(define-constant RISK-HIGH u3)
(define-constant RISK-CRITICAL u4)

;; data vars
(define-data-var next-sensor-id uint u1)
(define-data-var next-prediction-id uint u1)
(define-data-var total-sensors uint u0)
(define-data-var total-predictions uint u0)

;; data maps
(define-map sensors
  uint
  {
    owner: principal,
    location: {latitude: int, longitude: int},
    sensor-type: (string-ascii 50),
    is-active: bool,
    last-reading: uint,
    accuracy-score: uint
  }
)

(define-map sensor-readings
  {sensor-id: uint, timestamp: uint}
  {
    temperature: int,
    humidity: uint,
    pressure: uint,
    wind-speed: uint,
    seismic-activity: uint,
    data-hash: (buff 32)
  }
)

(define-map disaster-predictions
  uint
  {
    predictor: principal,
    disaster-type: uint,
    location: {latitude: int, longitude: int},
    risk-level: uint,
    confidence-score: uint,
    prediction-time: uint,
    expiry-time: uint,
    is-validated: bool,
    accuracy-rating: (optional uint)
  }
)

(define-map weather-patterns
  {region-id: uint, timestamp: uint}
  {
    pattern-type: (string-ascii 30),
    intensity: uint,
    movement-direction: uint,
    speed: uint,
    coverage-area: uint
  }
)

(define-map authorized-predictors principal bool)

;; public functions

;; Register a new sensor
(define-public (register-sensor (location {latitude: int, longitude: int}) (sensor-type (string-ascii 50)))
  (let
    (
      (sensor-id (var-get next-sensor-id))
    )
    (map-set sensors sensor-id
      {
        owner: tx-sender,
        location: location,
        sensor-type: sensor-type,
        is-active: true,
        last-reading: u0,
        accuracy-score: u100
      }
    )
    (var-set next-sensor-id (+ sensor-id u1))
    (var-set total-sensors (+ (var-get total-sensors) u1))
    (ok sensor-id)
  )
)

;; Submit sensor reading
(define-public (submit-sensor-reading 
    (sensor-id uint) 
    (temperature int) 
    (humidity uint) 
    (pressure uint) 
    (wind-speed uint) 
    (seismic-activity uint)
    (data-hash (buff 32))
  )
  (let
    (
      (sensor (unwrap! (map-get? sensors sensor-id) err-not-found))
      (timestamp (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (asserts! (is-eq (get owner sensor) tx-sender) err-unauthorized)
    (map-set sensor-readings {sensor-id: sensor-id, timestamp: timestamp}
      {
        temperature: temperature,
        humidity: humidity,
        pressure: pressure,
        wind-speed: wind-speed,
        seismic-activity: seismic-activity,
        data-hash: data-hash
      }
    )
    (map-set sensors sensor-id
      (merge sensor {last-reading: timestamp})
    )
    (ok true)
  )
)

;; Create disaster prediction
(define-public (create-prediction
    (disaster-type uint)
    (location {latitude: int, longitude: int})
    (risk-level uint)
    (confidence-score uint)
    (prediction-timeframe uint)
  )
  (let
    (
      (prediction-id (var-get next-prediction-id))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (asserts! (default-to false (map-get? authorized-predictors tx-sender)) err-unauthorized)
    (asserts! (and (<= disaster-type u6) (>= disaster-type u1)) err-invalid-data)
    (asserts! (and (<= risk-level u4) (>= risk-level u1)) err-invalid-data)
    (asserts! (<= confidence-score u100) err-invalid-data)
    
    (map-set disaster-predictions prediction-id
      {
        predictor: tx-sender,
        disaster-type: disaster-type,
        location: location,
        risk-level: risk-level,
        confidence-score: confidence-score,
        prediction-time: current-time,
        expiry-time: (+ current-time prediction-timeframe),
        is-validated: false,
        accuracy-rating: none
      }
    )
    (var-set next-prediction-id (+ prediction-id u1))
    (var-set total-predictions (+ (var-get total-predictions) u1))
    (ok prediction-id)
  )
)

;; Update weather pattern
(define-public (update-weather-pattern
    (region-id uint)
    (pattern-type (string-ascii 30))
    (intensity uint)
    (movement-direction uint)
    (speed uint)
    (coverage-area uint)
  )
  (let
    (
      (timestamp (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (asserts! (default-to false (map-get? authorized-predictors tx-sender)) err-unauthorized)
    (map-set weather-patterns {region-id: region-id, timestamp: timestamp}
      {
        pattern-type: pattern-type,
        intensity: intensity,
        movement-direction: movement-direction,
        speed: speed,
        coverage-area: coverage-area
      }
    )
    (ok true)
  )
)

;; Authorize predictor
(define-public (authorize-predictor (predictor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-predictors predictor true)
    (ok true)
  )
)

;; Validate prediction accuracy
(define-public (validate-prediction (prediction-id uint) (accuracy-rating uint))
  (let
    (
      (prediction (unwrap! (map-get? disaster-predictions prediction-id) err-not-found))
    )
    (asserts! (default-to false (map-get? authorized-predictors tx-sender)) err-unauthorized)
    (asserts! (<= accuracy-rating u100) err-invalid-data)
    
    (map-set disaster-predictions prediction-id
      (merge prediction {
        is-validated: true,
        accuracy-rating: (some accuracy-rating)
      })
    )
    (ok true)
  )
)

;; read only functions

;; Get sensor information
(define-read-only (get-sensor-info (sensor-id uint))
  (map-get? sensors sensor-id)
)

;; Get sensor reading
(define-read-only (get-sensor-reading (sensor-id uint) (timestamp uint))
  (map-get? sensor-readings {sensor-id: sensor-id, timestamp: timestamp})
)

;; Get prediction information
(define-read-only (get-prediction-info (prediction-id uint))
  (map-get? disaster-predictions prediction-id)
)

;; Get weather pattern
(define-read-only (get-weather-pattern (region-id uint) (timestamp uint))
  (map-get? weather-patterns {region-id: region-id, timestamp: timestamp})
)

;; Check if predictor is authorized
(define-read-only (is-authorized-predictor (predictor principal))
  (default-to false (map-get? authorized-predictors predictor))
)

;; Get total statistics
(define-read-only (get-statistics)
  {
    total-sensors: (var-get total-sensors),
    total-predictions: (var-get total-predictions),
    next-sensor-id: (var-get next-sensor-id),
    next-prediction-id: (var-get next-prediction-id)
  }
)

;; Calculate risk assessment for region
(define-read-only (calculate-regional-risk (region-id uint) (time-window uint))
  (let
    (
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
      (start-time (- current-time time-window))
    )
    ;; Simplified risk calculation - in real implementation would aggregate multiple data sources
    (ok {
      region-id: region-id,
      overall-risk: RISK-MEDIUM,
      confidence: u75,
      last-updated: current-time
    })
  )
)

;; private functions

;; Calculate sensor accuracy based on historical data
(define-private (calculate-sensor-accuracy (sensor-id uint))
  (let
    (
      (sensor (unwrap! (map-get? sensors sensor-id) u0))
    )
    ;; Simplified accuracy calculation
    (get accuracy-score sensor)
  )
)

