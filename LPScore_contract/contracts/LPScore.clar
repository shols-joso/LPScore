;; title: LPScore
;; version: 1.0.0
;; summary: Liquidity Provider Reputation System
;; description: A reputation contract measuring LP pool stability, impermanent loss management,
;;              and long-term position tracking with performance oracles.

;; =====================
;; TRAITS
;; =====================

;; =====================
;; CONSTANTS
;; =====================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-POOL-NOT-FOUND (err u101))
(define-constant ERR-POSITION-NOT-FOUND (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-POOL-EXISTS (err u104))
(define-constant ERR-POSITION-EXISTS (err u105))
(define-constant ERR-ORACLE-NOT-AUTHORIZED (err u106))
(define-constant ERR-INVALID-SCORE (err u107))
(define-constant ERR-INSUFFICIENT-LIQUIDITY (err u108))
(define-constant ERR-INVALID-POOL-ID (err u109))

;; Score calculation constants
(define-constant SCORE-PRECISION u1000000) ;; 6 decimal places for precision
(define-constant MAX-REPUTATION-SCORE u100000000) ;; Max score: 100 with 6 decimals
(define-constant BASE-STABILITY-WEIGHT u40) ;; 40% weight for stability
(define-constant BASE-IL-WEIGHT u30) ;; 30% weight for IL management
(define-constant BASE-LONGEVITY-WEIGHT u30) ;; 30% weight for longevity
(define-constant BLOCKS-PER-DAY u144) ;; Approximate blocks per day on Stacks
(define-constant MIN-POSITION-DURATION u1008) ;; Minimum 7 days (1008 blocks)

;; =====================
;; DATA VARIABLES
;; =====================

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Pool counter for unique IDs
(define-data-var pool-counter uint u0)

;; Global statistics
(define-data-var total-pools uint u0)
(define-data-var total-lp-providers uint u0)
(define-data-var total-liquidity-tracked uint u0)

;; =====================
;; DATA MAPS
;; =====================

;; Liquidity Pool information
(define-map pools
    { pool-id: uint }
    {
        pool-name: (string-ascii 64),
        token-a: principal,
        token-b: principal,
        total-liquidity: uint,
        stability-index: uint,
        created-at: uint,
        is-active: bool,
        total-providers: uint
    }
)

;; LP Provider positions in pools
(define-map lp-positions
    { pool-id: uint, provider: principal }
    {
        liquidity-amount: uint,
        entry-block: uint,
        last-update-block: uint,
        initial-value: uint,
        current-value: uint,
        withdrawals-count: uint,
        deposits-count: uint,
        is-active: bool
    }
)

;; LP Provider reputation scores
(define-map lp-reputation
    { provider: principal }
    {
        overall-score: uint,
        stability-score: uint,
        il-management-score: uint,
        longevity-score: uint,
        total-positions: uint,
        active-positions: uint,
        last-updated: uint,
        total-value-locked: uint
    }
)

;; Performance oracle data for pools
(define-map pool-performance
    { pool-id: uint }
    {
        avg-apr: uint,
        volatility-index: uint,
        il-ratio: uint,
        last-oracle-update: uint,
        oracle-provider: principal
    }
)

;; Authorized oracles
(define-map authorized-oracles
    { oracle: principal }
    { is-authorized: bool, added-at: uint }
)

;; Historical snapshots for providers (simplified)
(define-map provider-history
    { provider: principal, snapshot-id: uint }
    {
        block-height: uint,
        total-score: uint,
        total-value: uint
    }
)

;; Provider snapshot counter
(define-map provider-snapshot-counter
    { provider: principal }
    { count: uint }
)

;; =====================
;; HELPER FUNCTIONS
;; =====================

;; Get minimum of two uint values
(define-private (min-uint (a uint) (b uint))
    (if (<= a b) a b)
)

;; =====================
;; AUTHORIZATION FUNCTIONS
;; =====================

;; Check if caller is contract owner
(define-private (is-contract-owner)
    (is-eq tx-sender (var-get contract-owner))
)

;; Check if caller is authorized oracle
(define-private (is-authorized-oracle (oracle principal))
    (default-to false (get is-authorized (map-get? authorized-oracles { oracle: oracle })))
)

;; =====================
;; ADMIN FUNCTIONS
;; =====================

;; Transfer contract ownership
(define-public (transfer-ownership (new-owner principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (var-set contract-owner new-owner)
        (ok true)
    )
)

;; Add authorized oracle
(define-public (add-oracle (oracle principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (map-set authorized-oracles
            { oracle: oracle }
            { is-authorized: true, added-at: stacks-block-height }
        )
        (ok true)
    )
)

;; Remove authorized oracle
(define-public (remove-oracle (oracle principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (map-set authorized-oracles
            { oracle: oracle }
            { is-authorized: false, added-at: u0 }
        )
        (ok true)
    )
)

;; =====================
;; POOL MANAGEMENT FUNCTIONS
;; =====================

;; Create a new liquidity pool
(define-public (create-pool (pool-name (string-ascii 64)) (token-a principal) (token-b principal))
    (let
        (
            (new-pool-id (+ (var-get pool-counter) u1))
        )
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (map-set pools
            { pool-id: new-pool-id }
            {
                pool-name: pool-name,
                token-a: token-a,
                token-b: token-b,
                total-liquidity: u0,
                stability-index: SCORE-PRECISION,
                created-at: stacks-block-height,
                is-active: true,
                total-providers: u0
            }
        )
        (var-set pool-counter new-pool-id)
        (var-set total-pools (+ (var-get total-pools) u1))
        (ok new-pool-id)
    )
)

;; Deactivate a pool
(define-public (deactivate-pool (pool-id uint))
    (let
        (
            (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-POOL-NOT-FOUND))
        )
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (map-set pools
            { pool-id: pool-id }
            (merge pool { is-active: false })
        )
        (ok true)
    )
)

;; =====================
;; LP POSITION FUNCTIONS
;; =====================

;; Register a new LP position or add to existing
(define-public (register-position (pool-id uint) (liquidity-amount uint) (initial-value uint))
    (let
        (
            (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-POOL-NOT-FOUND))
            (existing-position (map-get? lp-positions { pool-id: pool-id, provider: tx-sender }))
            (provider-rep (default-to
                {
                    overall-score: u0,
                    stability-score: u0,
                    il-management-score: u0,
                    longevity-score: u0,
                    total-positions: u0,
                    active-positions: u0,
                    last-updated: u0,
                    total-value-locked: u0
                }
                (map-get? lp-reputation { provider: tx-sender })
            ))
        )
        (asserts! (> liquidity-amount u0) ERR-INVALID-AMOUNT)
        (asserts! (get is-active pool) ERR-POOL-NOT-FOUND)

        (match existing-position
            position
            ;; Update existing position
            (begin
                (map-set lp-positions
                    { pool-id: pool-id, provider: tx-sender }
                    {
                        liquidity-amount: (+ (get liquidity-amount position) liquidity-amount),
                        entry-block: (get entry-block position),
                        last-update-block: stacks-block-height,
                        initial-value: (+ (get initial-value position) initial-value),
                        current-value: (+ (get current-value position) initial-value),
                        withdrawals-count: (get withdrawals-count position),
                        deposits-count: (+ (get deposits-count position) u1),
                        is-active: true
                    }
                )
                ;; Update pool liquidity
                (map-set pools
                    { pool-id: pool-id }
                    (merge pool { total-liquidity: (+ (get total-liquidity pool) liquidity-amount) })
                )
                ;; Update provider reputation
                (map-set lp-reputation
                    { provider: tx-sender }
                    (merge provider-rep {
                        total-value-locked: (+ (get total-value-locked provider-rep) initial-value),
                        last-updated: stacks-block-height
                    })
                )
                (var-set total-liquidity-tracked (+ (var-get total-liquidity-tracked) liquidity-amount))
                (ok true)
            )
            ;; Create new position
            (begin
                (map-set lp-positions
                    { pool-id: pool-id, provider: tx-sender }
                    {
                        liquidity-amount: liquidity-amount,
                        entry-block: stacks-block-height,
                        last-update-block: stacks-block-height,
                        initial-value: initial-value,
                        current-value: initial-value,
                        withdrawals-count: u0,
                        deposits-count: u1,
                        is-active: true
                    }
                )
                ;; Update pool
                (map-set pools
                    { pool-id: pool-id }
                    (merge pool {
                        total-liquidity: (+ (get total-liquidity pool) liquidity-amount),
                        total-providers: (+ (get total-providers pool) u1)
                    })
                )
                ;; Update or create provider reputation
                (map-set lp-reputation
                    { provider: tx-sender }
                    (merge provider-rep {
                        total-positions: (+ (get total-positions provider-rep) u1),
                        active-positions: (+ (get active-positions provider-rep) u1),
                        total-value-locked: (+ (get total-value-locked provider-rep) initial-value),
                        last-updated: stacks-block-height
                    })
                )
                (var-set total-lp-providers (+ (var-get total-lp-providers) u1))
                (var-set total-liquidity-tracked (+ (var-get total-liquidity-tracked) liquidity-amount))
                (ok true)
            )
        )
    )
)

;; Withdraw from LP position
(define-public (withdraw-position (pool-id uint) (withdraw-amount uint))
    (let
        (
            (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-POOL-NOT-FOUND))
            (position (unwrap! (map-get? lp-positions { pool-id: pool-id, provider: tx-sender }) ERR-POSITION-NOT-FOUND))
            (provider-rep (unwrap! (map-get? lp-reputation { provider: tx-sender }) ERR-POSITION-NOT-FOUND))
        )
        (asserts! (>= (get liquidity-amount position) withdraw-amount) ERR-INSUFFICIENT-LIQUIDITY)
        (asserts! (> withdraw-amount u0) ERR-INVALID-AMOUNT)

        (let
            (
                (new-liquidity (- (get liquidity-amount position) withdraw-amount))
                (is-full-withdrawal (is-eq new-liquidity u0))
            )
            ;; Update position
            (map-set lp-positions
                { pool-id: pool-id, provider: tx-sender }
                {
                    liquidity-amount: new-liquidity,
                    entry-block: (get entry-block position),
                    last-update-block: stacks-block-height,
                    initial-value: (get initial-value position),
                    current-value: (get current-value position),
                    withdrawals-count: (+ (get withdrawals-count position) u1),
                    deposits-count: (get deposits-count position),
                    is-active: (not is-full-withdrawal)
                }
            )
            ;; Update pool
            (map-set pools
                { pool-id: pool-id }
                (merge pool {
                    total-liquidity: (- (get total-liquidity pool) withdraw-amount),
                    total-providers: (if is-full-withdrawal
                        (- (get total-providers pool) u1)
                        (get total-providers pool)
                    )
                })
            )
            ;; Update provider reputation
            (map-set lp-reputation
                { provider: tx-sender }
                (merge provider-rep {
                    active-positions: (if is-full-withdrawal
                        (- (get active-positions provider-rep) u1)
                        (get active-positions provider-rep)
                    ),
                    last-updated: stacks-block-height
                })
            )
            (var-set total-liquidity-tracked (- (var-get total-liquidity-tracked) withdraw-amount))
            (ok true)
        )
    )
)

;; =====================
;; ORACLE FUNCTIONS
;; =====================

;; Update pool performance metrics (oracle only)
(define-public (update-pool-performance
    (pool-id uint)
    (avg-apr uint)
    (volatility-index uint)
    (il-ratio uint))
    (begin
        (asserts! (is-authorized-oracle tx-sender) ERR-ORACLE-NOT-AUTHORIZED)
        (asserts! (is-some (map-get? pools { pool-id: pool-id })) ERR-POOL-NOT-FOUND)

        (map-set pool-performance
            { pool-id: pool-id }
            {
                avg-apr: avg-apr,
                volatility-index: volatility-index,
                il-ratio: il-ratio,
                last-oracle-update: stacks-block-height,
                oracle-provider: tx-sender
            }
        )
        (ok true)
    )
)

;; Update position current value (oracle only)
(define-public (update-position-value (pool-id uint) (provider principal) (new-value uint))
    (let
        (
            (position (unwrap! (map-get? lp-positions { pool-id: pool-id, provider: provider }) ERR-POSITION-NOT-FOUND))
        )
        (asserts! (is-authorized-oracle tx-sender) ERR-ORACLE-NOT-AUTHORIZED)

        (map-set lp-positions
            { pool-id: pool-id, provider: provider }
            (merge position {
                current-value: new-value,
                last-update-block: stacks-block-height
            })
        )
        (ok true)
    )
)

;; =====================
;; SCORE CALCULATION FUNCTIONS
;; =====================

;; Calculate stability score based on position consistency
(define-private (calculate-stability-score (position {
    liquidity-amount: uint,
    entry-block: uint,
    last-update-block: uint,
    initial-value: uint,
    current-value: uint,
    withdrawals-count: uint,
    deposits-count: uint,
    is-active: bool
}))
    (let
        (
            (total-actions (+ (get withdrawals-count position) (get deposits-count position)))
            (position-duration (- stacks-block-height (get entry-block position)))
            ;; Fewer withdrawals relative to deposits = more stable
            (withdrawal-ratio (if (> total-actions u0)
                (/ (* (get withdrawals-count position) SCORE-PRECISION) total-actions)
                u0
            ))
            ;; Base score decreases with more withdrawals
            (base-score (if (> withdrawal-ratio u0)
                (- SCORE-PRECISION (/ withdrawal-ratio u2))
                SCORE-PRECISION
            ))
        )
        ;; Apply duration bonus (longer positions are more stable)
        (if (> position-duration MIN-POSITION-DURATION)
            (min-uint MAX-REPUTATION-SCORE (+ base-score (/ position-duration BLOCKS-PER-DAY)))
            base-score
        )
    )
)

;; Calculate impermanent loss management score
(define-private (calculate-il-score (position {
    liquidity-amount: uint,
    entry-block: uint,
    last-update-block: uint,
    initial-value: uint,
    current-value: uint,
    withdrawals-count: uint,
    deposits-count: uint,
    is-active: bool
}))
    (let
        (
            (initial-val (get initial-value position))
            (current-val (get current-value position))
        )
        (if (is-eq initial-val u0)
            u0
            (if (>= current-val initial-val)
                ;; No IL or positive return
                MAX-REPUTATION-SCORE
                ;; Calculate IL impact (higher score = better IL management)
                (/ (* current-val MAX-REPUTATION-SCORE) initial-val)
            )
        )
    )
)

;; Calculate longevity score based on position duration
(define-private (calculate-longevity-score (entry-block uint))
    (let
        (
            (duration (- stacks-block-height entry-block))
            (days-active (/ duration BLOCKS-PER-DAY))
        )
        ;; Score increases with time, capped at max
        (min-uint MAX-REPUTATION-SCORE (* days-active SCORE-PRECISION))
    )
)

;; Update provider's overall reputation score
(define-public (update-reputation-score (pool-id uint))
    (let
        (
            (position (unwrap! (map-get? lp-positions { pool-id: pool-id, provider: tx-sender }) ERR-POSITION-NOT-FOUND))
            (provider-rep (default-to
                {
                    overall-score: u0,
                    stability-score: u0,
                    il-management-score: u0,
                    longevity-score: u0,
                    total-positions: u1,
                    active-positions: u1,
                    last-updated: u0,
                    total-value-locked: u0
                }
                (map-get? lp-reputation { provider: tx-sender })
            ))
            (stability (calculate-stability-score position))
            (il-score (calculate-il-score position))
            (longevity (calculate-longevity-score (get entry-block position)))
            ;; Weighted average calculation
            (weighted-score (/
                (+
                    (+ (* stability BASE-STABILITY-WEIGHT) (* il-score BASE-IL-WEIGHT))
                    (* longevity BASE-LONGEVITY-WEIGHT)
                )
                u100
            ))
        )
        (map-set lp-reputation
            { provider: tx-sender }
            (merge provider-rep {
                overall-score: weighted-score,
                stability-score: stability,
                il-management-score: il-score,
                longevity-score: longevity,
                last-updated: stacks-block-height
            })
        )
        ;; Create history snapshot
        (let
            (
                (snapshot-data (default-to { count: u0 } (map-get? provider-snapshot-counter { provider: tx-sender })))
                (new-snapshot-id (+ (get count snapshot-data) u1))
            )
            (map-set provider-history
                { provider: tx-sender, snapshot-id: new-snapshot-id }
                {
                    block-height: stacks-block-height,
                    total-score: weighted-score,
                    total-value: (get current-value position)
                }
            )
            (map-set provider-snapshot-counter
                { provider: tx-sender }
                { count: new-snapshot-id }
            )
        )
        (ok weighted-score)
    )
)

;; =====================
;; READ-ONLY FUNCTIONS
;; =====================

;; Get pool information
(define-read-only (get-pool (pool-id uint))
    (map-get? pools { pool-id: pool-id })
)

;; Get LP position
(define-read-only (get-position (pool-id uint) (provider principal))
    (map-get? lp-positions { pool-id: pool-id, provider: provider })
)

;; Get provider reputation
(define-read-only (get-reputation (provider principal))
    (map-get? lp-reputation { provider: provider })
)

;; Get pool performance metrics
(define-read-only (get-pool-performance (pool-id uint))
    (map-get? pool-performance { pool-id: pool-id })
)

;; Get provider's overall score
(define-read-only (get-provider-score (provider principal))
    (default-to u0 (get overall-score (map-get? lp-reputation { provider: provider })))
)

;; Get total pools count
(define-read-only (get-total-pools)
    (var-get total-pools)
)

;; Get total LP providers
(define-read-only (get-total-providers)
    (var-get total-lp-providers)
)

;; Get total liquidity tracked
(define-read-only (get-total-liquidity)
    (var-get total-liquidity-tracked)
)

;; Check if oracle is authorized
(define-read-only (is-oracle-authorized (oracle principal))
    (is-authorized-oracle oracle)
)

;; Get contract owner
(define-read-only (get-contract-owner)
    (var-get contract-owner)
)

;; Get provider history snapshot
(define-read-only (get-provider-snapshot (provider principal) (snapshot-id uint))
    (map-get? provider-history { provider: provider, snapshot-id: snapshot-id })
)

;; Get provider snapshot count
(define-read-only (get-provider-snapshot-count (provider principal))
    (default-to u0 (get count (map-get? provider-snapshot-counter { provider: provider })))
)

;; Calculate current position score without updating state
(define-read-only (preview-position-score (pool-id uint) (provider principal))
    (match (map-get? lp-positions { pool-id: pool-id, provider: provider })
        position
        (let
            (
                (stability (calculate-stability-score position))
                (il-score (calculate-il-score position))
                (longevity (calculate-longevity-score (get entry-block position)))
                (weighted-score (/
                    (+
                        (+ (* stability BASE-STABILITY-WEIGHT) (* il-score BASE-IL-WEIGHT))
                        (* longevity BASE-LONGEVITY-WEIGHT)
                    )
                    u100
                ))
            )
            (some {
                overall: weighted-score,
                stability: stability,
                il-management: il-score,
                longevity: longevity
            })
        )
        none
    )
)

;; Get position duration in blocks
(define-read-only (get-position-duration (pool-id uint) (provider principal))
    (match (map-get? lp-positions { pool-id: pool-id, provider: provider })
        position (some (- stacks-block-height (get entry-block position)))
        none
    )
)

;; Check if position meets minimum duration requirement
(define-read-only (meets-min-duration (pool-id uint) (provider principal))
    (match (get-position-duration pool-id provider)
        duration (>= duration MIN-POSITION-DURATION)
        false
    )
)
