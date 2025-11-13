;; Flex KPI Model Contract
;; Tracks kW shed, kWh shifted, rebound control, and customer fatigue metrics

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-invalid-value (err u203))
(define-constant err-already-recorded (err u204))
(define-constant err-fatigue-limit (err u205))

;; Fatigue thresholds
(define-constant max-events-per-month u8)
(define-constant high-fatigue-threshold u6)
(define-constant critical-fatigue-threshold u10)

;; Performance score weights (out of 100)
(define-constant weight-kw-shed u40)
(define-constant weight-kwh-shifted u30)
(define-constant weight-rebound-control u20)
(define-constant weight-reliability u10)

;; Data Variables
(define-data-var portfolio-total-shed-kw uint u0)
(define-data-var portfolio-total-shift-kwh uint u0)
(define-data-var total-participants uint u0)
(define-data-var analytics-operator principal contract-owner)

;; Data Maps
(define-map participant-kpis
    { participant: principal, event-id: uint }
    {
        kw-shed: uint,
        kwh-shifted: uint,
        rebound-kw: uint,
        baseline-kw: uint,
        actual-kw: uint,
        performance-score: uint,
        timestamp: uint
    }
)

(define-map customer-fatigue
    { participant: principal }
    {
        total-events: uint,
        events-this-month: uint,
        last-event-block: uint,
        fatigue-score: uint,
        rest-recommended: bool
    }
)

(define-map event-portfolio-metrics
    { event-id: uint }
    {
        total-kw-shed: uint,
        total-kwh-shifted: uint,
        avg-rebound-kw: uint,
        participant-count: uint,
        avg-performance-score: uint,
        event-success: bool
    }
)

(define-map rebound-tracking
    { participant: principal, event-id: uint }
    {
        pre-event-avg-kw: uint,
        during-event-kw: uint,
        post-event-kw: uint,
        rebound-ratio: uint,
        controlled: bool
    }
)

(define-map operator-permissions
    { operator: principal }
    { authorized: bool }
)

;; Private Functions
(define-private (is-operator (caller principal))
    (or 
        (is-eq caller contract-owner)
        (default-to false (get authorized (map-get? operator-permissions { operator: caller })))
    )
)

(define-private (calculate-performance-score (kw-shed uint) (target-kw uint) (kwh-shifted uint) (rebound-controlled bool))
    (let
        (
            (shed-score (if (> target-kw u0) 
                           (/ (* kw-shed weight-kw-shed) target-kw)
                           u0))
            (shift-score (/ (* kwh-shifted weight-kwh-shifted) u100))
            (rebound-score (if rebound-controlled weight-rebound-control u0))
            (reliability-score weight-reliability)
        )
        (+ shed-score (+ shift-score (+ rebound-score reliability-score)))
    )
)

(define-public (update-fatigue (participant principal))
    (let
        (
            (current-fatigue (default-to 
                { total-events: u0, events-this-month: u0, last-event-block: u0, fatigue-score: u0, rest-recommended: false }
                (map-get? customer-fatigue { participant: participant })))
            (new-total (+ (get total-events current-fatigue) u1))
            (new-monthly (+ (get events-this-month current-fatigue) u1))
            (new-score (+ (get fatigue-score current-fatigue) u1))
        )
        (asserts! (is-operator tx-sender) err-unauthorized)
        (map-set customer-fatigue
            { participant: participant }
            {
                total-events: new-total,
                events-this-month: new-monthly,
                last-event-block: stacks-block-height,
                fatigue-score: new-score,
                rest-recommended: (>= new-monthly high-fatigue-threshold)
            }
        )
        (ok true)
    )
)

(define-private (calculate-rebound-ratio (during-kw uint) (post-kw uint))
    (if (> during-kw u0)
        (/ (* (- post-kw during-kw) u100) during-kw)
        u0
    )
)

;; Read-only Functions
(define-read-only (get-participant-kpis (participant principal) (event-id uint))
    (ok (map-get? participant-kpis { participant: participant, event-id: event-id }))
)

(define-read-only (get-fatigue-status (participant principal))
    (ok (map-get? customer-fatigue { participant: participant }))
)

(define-read-only (get-portfolio-metrics (event-id uint))
    (ok (map-get? event-portfolio-metrics { event-id: event-id }))
)

(define-read-only (get-rebound-data (participant principal) (event-id uint))
    (ok (map-get? rebound-tracking { participant: participant, event-id: event-id }))
)

(define-read-only (get-portfolio-totals)
    (ok {
        total-shed-kw: (var-get portfolio-total-shed-kw),
        total-shift-kwh: (var-get portfolio-total-shift-kwh),
        total-participants: (var-get total-participants)
    })
)

(define-read-only (check-fatigue-limit (participant principal))
    (let
        (
            (fatigue (map-get? customer-fatigue { participant: participant }))
        )
        (ok (match fatigue
            data (< (get events-this-month data) max-events-per-month)
            true
        ))
    )
)

;; Public Functions

;; Record kW shed performance
(define-public (record-kw-shed (event-id uint) (participant principal) (baseline-kw uint) (actual-kw uint))
    (let
        (
            (kw-shed (if (> baseline-kw actual-kw) (- baseline-kw actual-kw) u0))
        )
        (asserts! (is-operator tx-sender) err-unauthorized)
        (asserts! (> baseline-kw u0) err-invalid-value)
        
        (var-set portfolio-total-shed-kw (+ (var-get portfolio-total-shed-kw) kw-shed))
        
        (ok kw-shed)
    )
)

;; Track energy time-shifting
(define-public (track-kwh-shift (event-id uint) (participant principal) (pre-event-kwh uint) (shifted-kwh uint))
    (begin
        (asserts! (is-operator tx-sender) err-unauthorized)
        (asserts! (> shifted-kwh u0) err-invalid-value)
        
        (var-set portfolio-total-shift-kwh (+ (var-get portfolio-total-shift-kwh) shifted-kwh))
        
        (ok shifted-kwh)
    )
)

;; Monitor post-event rebound
(define-public (monitor-rebound (event-id uint) (participant principal) (pre-kw uint) (during-kw uint) (post-kw uint))
    (let
        (
            (rebound-ratio (calculate-rebound-ratio during-kw post-kw))
            (controlled (< rebound-ratio u150))
        )
        (asserts! (is-operator tx-sender) err-unauthorized)
        
        (map-set rebound-tracking
            { participant: participant, event-id: event-id }
            {
                pre-event-avg-kw: pre-kw,
                during-event-kw: during-kw,
                post-event-kw: post-kw,
                rebound-ratio: rebound-ratio,
                controlled: controlled
            }
        )
        (ok controlled)
    )
)

;; Calculate comprehensive KPIs for participant
(define-public (calculate-participant-kpis (event-id uint) (participant principal) (baseline-kw uint) (actual-kw uint) (kwh-shifted uint) (target-kw uint))
    (let
        (
            (kw-shed (if (> baseline-kw actual-kw) (- baseline-kw actual-kw) u0))
            (rebound-data (map-get? rebound-tracking { participant: participant, event-id: event-id }))
            (rebound-kw (get post-event-kw (default-to { pre-event-avg-kw: u0, during-event-kw: u0, post-event-kw: u0, rebound-ratio: u0, controlled: true } rebound-data)))
            (rebound-controlled (get controlled (default-to { pre-event-avg-kw: u0, during-event-kw: u0, post-event-kw: u0, rebound-ratio: u0, controlled: true } rebound-data)))
            (perf-score (calculate-performance-score kw-shed target-kw kwh-shifted rebound-controlled))
        )
        (asserts! (is-operator tx-sender) err-unauthorized)
        (try! (update-fatigue participant))
        
        (map-set participant-kpis
            { participant: participant, event-id: event-id }
            {
                kw-shed: kw-shed,
                kwh-shifted: kwh-shifted,
                rebound-kw: rebound-kw,
                baseline-kw: baseline-kw,
                actual-kw: actual-kw,
                performance-score: perf-score,
                timestamp: stacks-block-height
            }
        )
        (ok perf-score)
    )
)

;; Aggregate portfolio-level metrics for an event
(define-public (aggregate-portfolio-metrics (event-id uint) (total-shed uint) (total-shift uint) (participant-count uint) (avg-score uint) (success bool))
    (begin
        (asserts! (is-operator tx-sender) err-unauthorized)
        (asserts! (> participant-count u0) err-invalid-value)
        
        (map-set event-portfolio-metrics
            { event-id: event-id }
            {
                total-kw-shed: total-shed,
                total-kwh-shifted: total-shift,
                avg-rebound-kw: u0,
                participant-count: participant-count,
                avg-performance-score: avg-score,
                event-success: success
            }
        )
        (ok true)
    )
)

;; Reset monthly fatigue counters
(define-public (reset-monthly-fatigue (participant principal))
    (let
        (
            (current-fatigue (unwrap! (map-get? customer-fatigue { participant: participant }) err-not-found))
        )
        (asserts! (is-operator tx-sender) err-unauthorized)
        
        (map-set customer-fatigue
            { participant: participant }
            (merge current-fatigue { 
                events-this-month: u0,
                fatigue-score: (/ (get fatigue-score current-fatigue) u2),
                rest-recommended: false
            })
        )
        (ok true)
    )
)

;; Check if participant should rest
(define-public (assess-fatigue (participant principal))
    (let
        (
            (fatigue (map-get? customer-fatigue { participant: participant }))
        )
        (ok (match fatigue
            data (get rest-recommended data)
            false
        ))
    )
)

;; Add authorized operator
(define-public (add-operator (new-operator principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set operator-permissions
            { operator: new-operator }
            { authorized: true }
        )
        (ok true)
    )
)

;; Remove operator
(define-public (remove-operator (operator-addr principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set operator-permissions
            { operator: operator-addr }
            { authorized: false }
        )
        (ok true)
    )
)

