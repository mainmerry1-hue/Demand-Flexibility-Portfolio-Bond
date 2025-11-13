;; Payout Curve Contract
;; Implements stair-stepped payouts with peak coincidence and reliability multipliers

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-not-found (err u301))
(define-constant err-unauthorized (err u302))
(define-constant err-invalid-amount (err u303))
(define-constant err-already-paid (err u304))
(define-constant err-insufficient-funds (err u305))
(define-constant err-invalid-tier (err u306))

;; Payout tier thresholds (percentage of target)
(define-constant tier-1-threshold u50)   ;; 50% of target
(define-constant tier-2-threshold u75)   ;; 75% of target
(define-constant tier-3-threshold u90)   ;; 90% of target
(define-constant tier-4-threshold u100)  ;; 100% of target
(define-constant tier-5-threshold u110)  ;; 110% of target (overperformance)

;; Base payout rates (in micro-STX per kW)
(define-constant tier-1-rate u100)
(define-constant tier-2-rate u150)
(define-constant tier-3-rate u200)
(define-constant tier-4-rate u250)
(define-constant tier-5-rate u300)

;; Multipliers (expressed as percentages: 150 = 1.5x)
(define-constant peak-coincidence-multiplier u150)
(define-constant high-reliability-multiplier u125)
(define-constant medium-reliability-multiplier u110)
(define-constant consistency-bonus u105)

;; Reliability thresholds
(define-constant high-reliability-threshold u95)
(define-constant medium-reliability-threshold u80)

;; Data Variables
(define-data-var total-payouts-distributed uint u0)
(define-data-var contract-balance uint u0)
(define-data-var treasury principal contract-owner)

;; Data Maps
(define-map payout-tiers
    { tier-id: uint }
    {
        threshold-percentage: uint,
        rate-per-kw: uint,
        tier-name: (string-ascii 50)
    }
)

(define-map participant-payouts
    { participant: principal, event-id: uint }
    {
        base-payout: uint,
        coincidence-bonus: uint,
        reliability-bonus: uint,
        total-payout: uint,
        paid: bool,
        payment-block: uint
    }
)

(define-map participant-reliability
    { participant: principal }
    {
        total-events: uint,
        successful-events: uint,
        reliability-score: uint,
        streak: uint
    }
)

(define-map event-payout-summary
    { event-id: uint }
    {
        total-base-payouts: uint,
        total-bonuses: uint,
        total-paid: uint,
        participant-count: uint,
        settlement-block: uint,
        finalized: bool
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

(define-private (calculate-tier (achieved uint) (target uint))
    (let
        (
            (percentage (if (> target u0) (/ (* achieved u100) target) u0))
        )
        (if (>= percentage tier-5-threshold) u5
            (if (>= percentage tier-4-threshold) u4
                (if (>= percentage tier-3-threshold) u3
                    (if (>= percentage tier-2-threshold) u2
                        (if (>= percentage tier-1-threshold) u1 u0)
                    )
                )
            )
        )
    )
)

(define-private (get-tier-rate (tier uint))
    (if (is-eq tier u5) tier-5-rate
        (if (is-eq tier u4) tier-4-rate
            (if (is-eq tier u3) tier-3-rate
                (if (is-eq tier u2) tier-2-rate
                    (if (is-eq tier u1) tier-1-rate u0)
                )
            )
        )
    )
)

(define-private (calculate-base-payout (kw-shed uint) (tier uint))
    (let
        (
            (rate (get-tier-rate tier))
        )
        (* kw-shed rate)
    )
)

(define-private (apply-multiplier (amount uint) (multiplier uint))
    (/ (* amount multiplier) u100)
)

(define-private (calculate-reliability-multiplier (score uint))
    (if (>= score high-reliability-threshold) high-reliability-multiplier
        (if (>= score medium-reliability-threshold) medium-reliability-multiplier
            u100
        )
    )
)

(define-private (update-reliability-score (participant principal) (success bool))
    (let
        (
            (current (default-to 
                { total-events: u0, successful-events: u0, reliability-score: u100, streak: u0 }
                (map-get? participant-reliability { participant: participant })))
            (new-total (+ (get total-events current) u1))
            (new-successful (if success (+ (get successful-events current) u1) (get successful-events current)))
            (new-score (if (> new-total u0) (/ (* new-successful u100) new-total) u100))
            (new-streak (if success (+ (get streak current) u1) u0))
        )
        (map-set participant-reliability
            { participant: participant }
            {
                total-events: new-total,
                successful-events: new-successful,
                reliability-score: new-score,
                streak: new-streak
            }
        )
        new-score
    )
)

;; Read-only Functions
(define-read-only (get-participant-payout (participant principal) (event-id uint))
    (ok (map-get? participant-payouts { participant: participant, event-id: event-id }))
)

(define-read-only (get-reliability-score (participant principal))
    (ok (map-get? participant-reliability { participant: participant }))
)

(define-read-only (get-event-settlement (event-id uint))
    (ok (map-get? event-payout-summary { event-id: event-id }))
)

(define-read-only (calculate-estimated-payout (kw-shed uint) (target-kw uint) (is-peak bool) (reliability-score uint))
    (let
        (
            (tier (calculate-tier kw-shed target-kw))
            (base (calculate-base-payout kw-shed tier))
            (with-peak (if is-peak (apply-multiplier base peak-coincidence-multiplier) base))
            (reliability-mult (calculate-reliability-multiplier reliability-score))
            (final (apply-multiplier with-peak reliability-mult))
        )
        (ok {
            tier: tier,
            base-payout: base,
            after-peak-bonus: with-peak,
            final-payout: final
        })
    )
)

(define-read-only (get-contract-balance)
    (ok (var-get contract-balance))
)

(define-read-only (get-total-distributed)
    (ok (var-get total-payouts-distributed))
)

;; Public Functions

;; Calculate and record payout for participant
(define-public (calculate-payout (event-id uint) (participant principal) (kw-shed uint) (target-kw uint) (is-peak-event bool))
    (let
        (
            (tier (calculate-tier kw-shed target-kw))
            (base-payout (calculate-base-payout kw-shed tier))
            (coincidence-bonus (if is-peak-event 
                (- (apply-multiplier base-payout peak-coincidence-multiplier) base-payout)
                u0))
            (reliability-data (default-to { total-events: u0, successful-events: u0, reliability-score: u100, streak: u0 } (map-get? participant-reliability { participant: participant })))
            (reliability-score (get reliability-score reliability-data))
            (reliability-mult (calculate-reliability-multiplier reliability-score))
            (base-with-peak (+ base-payout coincidence-bonus))
            (reliability-bonus (if (> reliability-mult u100)
                (- (apply-multiplier base-with-peak reliability-mult) base-with-peak)
                u0))
            (total (+ base-with-peak reliability-bonus))
        )
        (asserts! (is-operator tx-sender) err-unauthorized)
        (asserts! (> tier u0) err-invalid-amount)
        
        (map-set participant-payouts
            { participant: participant, event-id: event-id }
            {
                base-payout: base-payout,
                coincidence-bonus: coincidence-bonus,
                reliability-bonus: reliability-bonus,
                total-payout: total,
                paid: false,
                payment-block: u0
            }
        )
        (ok total)
    )
)

;; Execute payout to participant
(define-public (execute-payout (event-id uint) (participant principal))
    (let
        (
            (payout-data (unwrap! (map-get? participant-payouts { participant: participant, event-id: event-id }) err-not-found))
            (amount (get total-payout payout-data))
        )
        (asserts! (is-operator tx-sender) err-unauthorized)
        (asserts! (not (get paid payout-data)) err-already-paid)
        (asserts! (>= (var-get contract-balance) amount) err-insufficient-funds)
        
        (try! (as-contract (stx-transfer? amount tx-sender participant)))
        
        (var-set contract-balance (- (var-get contract-balance) amount))
        (var-set total-payouts-distributed (+ (var-get total-payouts-distributed) amount))
        
        (map-set participant-payouts
            { participant: participant, event-id: event-id }
            (merge payout-data { paid: true, payment-block: stacks-block-height })
        )
        (ok amount)
    )
)

;; Update participant reliability after event
(define-public (record-event-performance (participant principal) (success bool))
    (begin
        (asserts! (is-operator tx-sender) err-unauthorized)
        (ok (update-reliability-score participant success))
    )
)

;; Finalize event settlement
(define-public (finalize-event-settlement (event-id uint) (total-base uint) (total-bonuses uint) (participant-count uint))
    (begin
        (asserts! (is-operator tx-sender) err-unauthorized)
        (asserts! (> participant-count u0) err-invalid-amount)
        
        (map-set event-payout-summary
            { event-id: event-id }
            {
                total-base-payouts: total-base,
                total-bonuses: total-bonuses,
                total-paid: (+ total-base total-bonuses),
                participant-count: participant-count,
                settlement-block: stacks-block-height,
                finalized: true
            }
        )
        (ok true)
    )
)

;; Fund contract for payouts
(define-public (fund-contract (amount uint))
    (begin
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (var-set contract-balance (+ (var-get contract-balance) amount))
        (ok true)
    )
)

;; Withdraw excess funds (owner only)
(define-public (withdraw-funds (amount uint) (recipient principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (>= (var-get contract-balance) amount) err-insufficient-funds)
        
        (try! (as-contract (stx-transfer? amount tx-sender recipient)))
        (var-set contract-balance (- (var-get contract-balance) amount))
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

