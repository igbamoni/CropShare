;; CropShare - Decentralized Agricultural Harvest Financing Protocol
;; A farming investment platform for the Stacks blockchain

;; Constants
(define-constant FARM_MASTER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_HARVEST_NOT_FOUND (err u101))
(define-constant ERR_HARVEST_EXISTS (err u102))
(define-constant ERR_INSUFFICIENT_SEEDS (err u103))
(define-constant ERR_HARVEST_NOT_GROWING (err u104))
(define-constant ERR_ALREADY_INVESTED (err u105))
(define-constant ERR_INVESTMENT_FAILED (err u106))
(define-constant ERR_INVALID_QUANTITY (err u107))
(define-constant ERR_NO_INVESTOR (err u108))
(define-constant ERR_ALREADY_HARVESTED (err u109))
(define-constant ERR_NOT_FARMER (err u110))
(define-constant ERR_NOT_INVESTOR (err u111))
(define-constant ERR_CROP_WITHERED (err u112))
(define-constant ERR_CLAIM_FAILED (err u113))

;; Harvest stages
(define-constant STAGE_PLANNING u0)
(define-constant STAGE_GROWING u1)
(define-constant STAGE_HARVESTED u2)
(define-constant STAGE_WITHERED u3)

;; Data Variables
(define-data-var harvest-counter uint u0)
(define-data-var cooperative-fee-rate uint u250) ;; 2.5% (250 basis points)
(define-data-var total-harvests-planned uint u0)
(define-data-var total-investment-volume uint u0)

;; Data Maps
(define-map harvests
    uint
    {
        farmer: principal,
        investor: (optional principal),
        funding-needed: uint,
        seed-deposit: uint,
        yield-percentage: uint, ;; in basis points (e.g., 500 = 5%)
        growing-period: uint, ;; in blocks
        stage: uint,
        planned-at: uint,
        invested-at: (optional uint),
        harvested-at: (optional uint),
        maturity-block: (optional uint)
    }
)

(define-map farmer-harvest-count principal uint)
(define-map farmer-total-funded principal uint)
(define-map investor-total-invested principal uint)

;; Read-only functions
(define-read-only (get-harvest (harvest-id uint))
    (map-get? harvests harvest-id)
)

(define-read-only (get-harvest-counter)
    (ok (var-get harvest-counter))
)

(define-read-only (get-cooperative-fee)
    (ok (var-get cooperative-fee-rate))
)

(define-read-only (get-farmer-harvest-count (farmer principal))
    (default-to u0 (map-get? farmer-harvest-count farmer))
)

(define-read-only (get-farmer-total-funded (farmer principal))
    (default-to u0 (map-get? farmer-total-funded farmer))
)

(define-read-only (get-investor-total-invested (investor principal))
    (default-to u0 (map-get? investor-total-invested investor))
)

(define-read-only (get-total-harvests)
    (ok (var-get total-harvests-planned))
)

(define-read-only (get-total-investment-volume)
    (ok (var-get total-investment-volume))
)

(define-read-only (calculate-harvest-payout (harvest-id uint))
    (match (map-get? harvests harvest-id)
        harvest-data
        (let
            (
                (principal-amount (get funding-needed harvest-data))
                (yield-rate (get yield-percentage harvest-data))
                (yield-amount (/ (* principal-amount yield-rate) u10000))
                (total-payout (+ principal-amount yield-amount))
            )
            (ok total-payout)
        )
        ERR_HARVEST_NOT_FOUND
    )
)

(define-read-only (is-crop-withered (harvest-id uint))
    (match (map-get? harvests harvest-id)
        harvest-data
        (match (get maturity-block harvest-data)
            maturity-height
            (ok (> stacks-block-height maturity-height))
            (ok false)
        )
        ERR_HARVEST_NOT_FOUND
    )
)

;; Private functions
(define-private (increment-harvest-counter)
    (let ((current-counter (var-get harvest-counter)))
        (var-set harvest-counter (+ current-counter u1))
        current-counter
    )
)

(define-private (update-participant-stats (participant principal) (amount uint) (is-farmer bool))
    (begin
        (map-set farmer-harvest-count participant (+ (get-farmer-harvest-count participant) u1))
        (if is-farmer
            (map-set farmer-total-funded participant (+ (get-farmer-total-funded participant) amount))
            (map-set investor-total-invested participant (+ (get-investor-total-invested participant) amount))
        )
        true
    )
)

;; Public functions
(define-public (plan-harvest (funding-needed uint) (seed-deposit uint) (yield-percentage uint) (growing-period uint))
    (let
        (
            (harvest-id (increment-harvest-counter))
        )
        (asserts! (> funding-needed u0) ERR_INVALID_QUANTITY)
        (asserts! (>= seed-deposit (/ (* funding-needed u150) u100)) ERR_INSUFFICIENT_SEEDS)
        (asserts! (> growing-period u0) ERR_INVALID_QUANTITY)
        
        (try! (stx-transfer? seed-deposit tx-sender (as-contract tx-sender)))
        
        (map-set harvests harvest-id {
            farmer: tx-sender,
            investor: none,
            funding-needed: funding-needed,
            seed-deposit: seed-deposit,
            yield-percentage: yield-percentage,
            growing-period: growing-period,
            stage: STAGE_PLANNING,
            planned-at: stacks-block-height,
            invested-at: none,
            harvested-at: none,
            maturity-block: none
        })
        
        (update-participant-stats tx-sender funding-needed true)
        (var-set total-harvests-planned (+ (var-get total-harvests-planned) u1))
        
        (ok harvest-id)
    )
)

(define-public (invest-in-harvest (harvest-id uint))
    (let
        (
            (harvest (unwrap! (map-get? harvests harvest-id) ERR_HARVEST_NOT_FOUND))
            (funding-needed (get funding-needed harvest))
            (farmer (get farmer harvest))
            (growing-period (get growing-period harvest))
            (maturity-block (+ stacks-block-height growing-period))
        )
        (asserts! (is-eq (get stage harvest) STAGE_PLANNING) ERR_ALREADY_INVESTED)
        (asserts! (is-none (get investor harvest)) ERR_ALREADY_INVESTED)
        
        (try! (stx-transfer? funding-needed tx-sender farmer))
        
        (map-set harvests harvest-id (merge harvest {
            investor: (some tx-sender),
            stage: STAGE_GROWING,
            invested-at: (some stacks-block-height),
            maturity-block: (some maturity-block)
        }))
        
        (update-participant-stats tx-sender funding-needed false)
        (var-set total-investment-volume (+ (var-get total-investment-volume) funding-needed))
        
        (ok true)
    )
)

(define-public (complete-harvest (harvest-id uint))
    (let
        (
            (harvest (unwrap! (map-get? harvests harvest-id) ERR_HARVEST_NOT_FOUND))
            (farmer (get farmer harvest))
            (investor (unwrap! (get investor harvest) ERR_NO_INVESTOR))
            (seed-deposit (get seed-deposit harvest))
            (payout-amount (unwrap! (calculate-harvest-payout harvest-id) ERR_INVESTMENT_FAILED))
            (cooperative-fee (/ (* payout-amount (var-get cooperative-fee-rate)) u10000))
            (investor-payment (- payout-amount cooperative-fee))
        )
        (asserts! (is-eq tx-sender farmer) ERR_NOT_FARMER)
        (asserts! (is-eq (get stage harvest) STAGE_GROWING) ERR_HARVEST_NOT_GROWING)
        
        (try! (stx-transfer? investor-payment tx-sender investor))
        (try! (stx-transfer? cooperative-fee tx-sender FARM_MASTER))
        (try! (as-contract (stx-transfer? seed-deposit tx-sender farmer)))
        
        (map-set harvests harvest-id (merge harvest {
            stage: STAGE_HARVESTED,
            harvested-at: (some stacks-block-height)
        }))
        
        (ok true)
    )
)

(define-public (claim-withered-crop (harvest-id uint))
    (let
        (
            (harvest (unwrap! (map-get? harvests harvest-id) ERR_HARVEST_NOT_FOUND))
            (investor (unwrap! (get investor harvest) ERR_NO_INVESTOR))
            (seed-deposit (get seed-deposit harvest))
            (maturity-block (unwrap! (get maturity-block harvest) ERR_NO_INVESTOR))
        )
        (asserts! (is-eq tx-sender investor) ERR_NOT_INVESTOR)
        (asserts! (is-eq (get stage harvest) STAGE_GROWING) ERR_HARVEST_NOT_GROWING)
        (asserts! (> stacks-block-height maturity-block) ERR_HARVEST_NOT_GROWING)
        
        (try! (as-contract (stx-transfer? seed-deposit tx-sender investor)))
        
        (map-set harvests harvest-id (merge harvest {
            stage: STAGE_WITHERED
        }))
        
        (ok true)
    )
)

(define-public (cancel-harvest-plan (harvest-id uint))
    (let
        (
            (harvest (unwrap! (map-get? harvests harvest-id) ERR_HARVEST_NOT_FOUND))
            (farmer (get farmer harvest))
            (seed-deposit (get seed-deposit harvest))
        )
        (asserts! (is-eq tx-sender farmer) ERR_NOT_FARMER)
        (asserts! (is-eq (get stage harvest) STAGE_PLANNING) ERR_HARVEST_NOT_GROWING)
        (asserts! (is-none (get investor harvest)) ERR_ALREADY_INVESTED)
        
        (try! (as-contract (stx-transfer? seed-deposit tx-sender farmer)))
        
        (map-delete harvests harvest-id)
        
        (ok true)
    )
)

(define-public (update-cooperative-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender FARM_MASTER) ERR_NOT_AUTHORIZED)
        (asserts! (<= new-fee u1000) ERR_INVALID_QUANTITY) ;; Max 10%
        (var-set cooperative-fee-rate new-fee)
        (ok true)
    )
)