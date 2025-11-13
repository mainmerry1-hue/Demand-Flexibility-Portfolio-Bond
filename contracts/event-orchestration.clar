;; Event Orchestration Contract
;; Manages demand response event lifecycle: scheduling, telemetry, and verification

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-invalid-parameters (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-event-not-active (err u106))
(define-constant err-event-completed (err u107))

;; Event status codes
(define-constant status-scheduled u1)
(define-constant status-active u2)
(define-constant status-completed u3)
(define-constant status-verified u4)
(define-constant status-cancelled u5)

;; Data Variables
(define-data-var event-counter uint u0)
(define-data-var operator principal contract-owner)

;; Data Maps
(define-map events
    { event-id: uint }
    {
        creator: principal,
        start-time: uint,
        end-time: uint,
        target-reduction-kw: uint,
        status: uint,
        participants: uint,
        created-at: uint
    }
)

(define-map event-telemetry
    { event-id: uint, participant: principal }
    {
        baseline-kwh: uint,
        actual-kwh: uint,
        timestamp: uint,
        verified: bool
    }
)

(define-map participant-events
    { participant: principal, event-id: uint }
    { enrolled: bool, performance-score: uint }
)

(define-map event-verification
    { event-id: uint }
    {
        total-reduction-kw: uint,
        total-reduction-kwh: uint,
        verified-at: uint,
        verifier: principal,
        passed: bool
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

(define-private (calculate-reduction (baseline uint) (actual uint))
    (if (> baseline actual)
        (- baseline actual)
        u0
    )
)

(define-private (validate-time-range (start uint) (end uint))
    (and (> end start) (> start stacks-block-height))
)

(define-private (is-event-active (event-id uint))
    (match (map-get? events { event-id: event-id })
        event (is-eq (get status event) status-active)
        false
    )
)

;; Read-only Functions
(define-read-only (get-event (event-id uint))
    (ok (map-get? events { event-id: event-id }))
)

(define-read-only (get-event-telemetry (event-id uint) (participant principal))
    (ok (map-get? event-telemetry { event-id: event-id, participant: participant }))
)

(define-read-only (get-event-verification (event-id uint))
    (ok (map-get? event-verification { event-id: event-id }))
)

(define-read-only (get-participant-status (participant principal) (event-id uint))
    (ok (map-get? participant-events { participant: participant, event-id: event-id }))
)

(define-read-only (get-event-count)
    (ok (var-get event-counter))
)

(define-read-only (is-authorized-operator (operator-addr principal))
    (ok (is-operator operator-addr))
)

;; Public Functions

;; Create a new demand response event
(define-public (create-event (start-time uint) (end-time uint) (target-reduction-kw uint))
    (let
        (
            (event-id (+ (var-get event-counter) u1))
        )
        (asserts! (is-operator tx-sender) err-unauthorized)
        (asserts! (validate-time-range start-time end-time) err-invalid-parameters)
        (asserts! (> target-reduction-kw u0) err-invalid-parameters)
        
        (map-set events
            { event-id: event-id }
            {
                creator: tx-sender,
                start-time: start-time,
                end-time: end-time,
                target-reduction-kw: target-reduction-kw,
                status: status-scheduled,
                participants: u0,
                created-at: stacks-block-height
            }
        )
        (var-set event-counter event-id)
        (ok event-id)
    )
)

;; Activate an event when its start time arrives
(define-public (activate-event (event-id uint))
    (let
        (
            (event (unwrap! (map-get? events { event-id: event-id }) err-not-found))
        )
        (asserts! (is-operator tx-sender) err-unauthorized)
        (asserts! (is-eq (get status event) status-scheduled) err-invalid-status)
        (asserts! (>= stacks-block-height (get start-time event)) err-invalid-parameters)
        
        (map-set events
            { event-id: event-id }
            (merge event { status: status-active })
        )
        (ok true)
    )
)

;; Enroll participant in an event
(define-public (enroll-participant (event-id uint))
    (let
        (
            (event (unwrap! (map-get? events { event-id: event-id }) err-not-found))
        )
        (asserts! (is-eq (get status event) status-scheduled) err-invalid-status)
        (asserts! (< stacks-block-height (get start-time event)) err-invalid-parameters)
        
        (map-set participant-events
            { participant: tx-sender, event-id: event-id }
            { enrolled: true, performance-score: u0 }
        )
        
        (map-set events
            { event-id: event-id }
            (merge event { participants: (+ (get participants event) u1) })
        )
        (ok true)
    )
)

;; Record telemetry data for verification
(define-public (record-telemetry (event-id uint) (baseline-kwh uint) (actual-kwh uint))
    (let
        (
            (event (unwrap! (map-get? events { event-id: event-id }) err-not-found))
            (participant-status (unwrap! (map-get? participant-events { participant: tx-sender, event-id: event-id }) err-unauthorized))
        )
        (asserts! (get enrolled participant-status) err-unauthorized)
        (asserts! (or (is-eq (get status event) status-active) (is-eq (get status event) status-completed)) err-event-not-active)
        
        (map-set event-telemetry
            { event-id: event-id, participant: tx-sender }
            {
                baseline-kwh: baseline-kwh,
                actual-kwh: actual-kwh,
                timestamp: stacks-block-height,
                verified: false
            }
        )
        (ok true)
    )
)

;; Complete an event when end time is reached
(define-public (complete-event (event-id uint))
    (let
        (
            (event (unwrap! (map-get? events { event-id: event-id }) err-not-found))
        )
        (asserts! (is-operator tx-sender) err-unauthorized)
        (asserts! (is-eq (get status event) status-active) err-invalid-status)
        (asserts! (>= stacks-block-height (get end-time event)) err-invalid-parameters)
        
        (map-set events
            { event-id: event-id }
            (merge event { status: status-completed })
        )
        (ok true)
    )
)

;; Verify event and calculate total reductions
(define-public (verify-event (event-id uint) (total-reduction-kw uint) (total-reduction-kwh uint) (passed bool))
    (let
        (
            (event (unwrap! (map-get? events { event-id: event-id }) err-not-found))
        )
        (asserts! (is-operator tx-sender) err-unauthorized)
        (asserts! (is-eq (get status event) status-completed) err-invalid-status)
        
        (map-set event-verification
            { event-id: event-id }
            {
                total-reduction-kw: total-reduction-kw,
                total-reduction-kwh: total-reduction-kwh,
                verified-at: stacks-block-height,
                verifier: tx-sender,
                passed: passed
            }
        )
        
        (map-set events
            { event-id: event-id }
            (merge event { status: status-verified })
        )
        (ok true)
    )
)

;; Cancel an event
(define-public (cancel-event (event-id uint))
    (let
        (
            (event (unwrap! (map-get? events { event-id: event-id }) err-not-found))
        )
        (asserts! (is-operator tx-sender) err-unauthorized)
        (asserts! (or (is-eq (get status event) status-scheduled) (is-eq (get status event) status-active)) err-invalid-status)
        
        (map-set events
            { event-id: event-id }
            (merge event { status: status-cancelled })
        )
        (ok true)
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

;; Remove operator authorization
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

