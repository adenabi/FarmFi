;; FarmFi - Yield Farming Protocol for Stacks
;; Allows users to stake tokens and earn yields in a single transaction

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-amount (err u101))
(define-constant err-insufficient-balance (err u102))
(define-constant err-farm-not-found (err u103))
(define-constant err-slippage-exceeded (err u104))
(define-constant err-invalid-token (err u105))
(define-constant err-already-initialized (err u106))
(define-constant err-not-initialized (err u107))
(define-constant err-transfer-failed (err u108))

;; Data Variables
(define-data-var harvest-fee-rate uint u30) ;; 0.3% fee (30 basis points)
(define-data-var vault principal contract-owner)
(define-data-var total-harvests uint u0)
(define-data-var contract-paused bool false)

;; Data Maps
(define-map farming-plots
  { plot-id: uint }
  {
    seed-token: principal,
    reward-token: principal,
    seed-reserve: uint,
    reward-reserve: uint,
    total-crops: uint,
    active: bool
  }
)

(define-map farmer-stakes
  { farmer: principal, plot-id: uint }
  { stake-amount: uint }
)

(define-map plot-counter
  { counter: bool }
  { value: uint }
)

(define-map harvest-history
  { harvest-id: uint }
  {
    farmer: principal,
    plot-id: uint,
    amount-staked: uint,
    crops-earned: uint,
    timestamp: uint
  }
)

;; Initialize plot counter
(map-set plot-counter { counter: true } { value: u0 })

;; Read-only functions
(define-read-only (get-harvest-fee-rate)
  (ok (var-get harvest-fee-rate))
)

(define-read-only (get-vault)
  (ok (var-get vault))
)

(define-read-only (get-total-harvests)
  (ok (var-get total-harvests))
)

(define-read-only (is-paused)
  (ok (var-get contract-paused))
)

(define-read-only (get-plot (plot-id uint))
  (ok (map-get? farming-plots { plot-id: plot-id }))
)

(define-read-only (get-farmer-stakes (farmer principal) (plot-id uint))
  (ok (map-get? farmer-stakes { farmer: farmer, plot-id: plot-id }))
)

(define-read-only (get-plot-count)
  (ok (default-to u0 (get value (map-get? plot-counter { counter: true }))))
)

(define-read-only (get-harvest-history (harvest-id uint))
  (ok (map-get? harvest-history { harvest-id: harvest-id }))
)

(define-read-only (calculate-harvest-yield (plot-id uint) (amount-staked uint))
  (let (
    (plot (unwrap! (map-get? farming-plots { plot-id: plot-id }) err-farm-not-found))
    (seed-reserve (get seed-reserve plot))
    (reward-reserve (get reward-reserve plot))
    (total-crops (get total-crops plot))
    (fee (/ (* amount-staked (var-get harvest-fee-rate)) u10000))
    (amount-after-fee (- amount-staked fee))
    (seed-portion (/ amount-after-fee u2))
    (reward-portion (/ amount-after-fee u2))
  )
    (if (is-eq total-crops u0)
      (ok (* seed-portion reward-portion))
      (ok (/ (* (min seed-portion reward-portion) total-crops) (max seed-reserve reward-reserve)))
    )
  )
)

;; Private functions
(define-private (min (a uint) (b uint))
  (if (< a b) a b)
)

(define-private (max (a uint) (b uint))
  (if (> a b) a b)
)

(define-private (increment-plot-counter)
  (let (
    (current-count (default-to u0 (get value (map-get? plot-counter { counter: true }))))
    (new-count (+ current-count u1))
  )
    (map-set plot-counter { counter: true } { value: new-count })
    new-count
  )
)

;; Public functions
(define-public (create-farm-plot (seed-token principal) (reward-token principal))
  (let (
    (new-plot-id (increment-plot-counter))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (var-get contract-paused)) err-not-initialized)
    (asserts! (not (is-eq seed-token reward-token)) err-invalid-token)
    
    (ok (map-set farming-plots
      { plot-id: new-plot-id }
      {
        seed-token: seed-token,
        reward-token: reward-token,
        seed-reserve: u0,
        reward-reserve: u0,
        total-crops: u0,
        active: true
      }
    ))
  )
)

(define-public (plant-initial-seeds (plot-id uint) (seed-amount uint) (reward-amount uint))
  (let (
    (plot (unwrap! (map-get? farming-plots { plot-id: plot-id }) err-farm-not-found))
  )
    (asserts! (get active plot) err-farm-not-found)
    (asserts! (> seed-amount u0) err-invalid-amount)
    (asserts! (> reward-amount u0) err-invalid-amount)
    (asserts! (is-eq (get total-crops plot) u0) err-already-initialized)
    
    (let (
      (initial-crops (* seed-amount reward-amount))
      (farmer-current-stake (default-to u0 (get stake-amount (map-get? farmer-stakes { farmer: tx-sender, plot-id: plot-id }))))
    )
      (map-set farming-plots
        { plot-id: plot-id }
        (merge plot {
          seed-reserve: seed-amount,
          reward-reserve: reward-amount,
          total-crops: initial-crops
        })
      )
      
      (map-set farmer-stakes
        { farmer: tx-sender, plot-id: plot-id }
        { stake-amount: (+ farmer-current-stake initial-crops) }
      )
      
      (ok initial-crops)
    )
  )
)

(define-public (stake-and-farm (plot-id uint) (amount-staked uint) (min-crops-out uint))
  (let (
    (plot (unwrap! (map-get? farming-plots { plot-id: plot-id }) err-farm-not-found))
    (seed-reserve (get seed-reserve plot))
    (reward-reserve (get reward-reserve plot))
    (total-crops (get total-crops plot))
  )
    (asserts! (not (var-get contract-paused)) err-not-initialized)
    (asserts! (get active plot) err-farm-not-found)
    (asserts! (> amount-staked u0) err-invalid-amount)
    (asserts! (> total-crops u0) err-not-initialized)
    
    (let (
      (fee (/ (* amount-staked (var-get harvest-fee-rate)) u10000))
      (amount-after-fee (- amount-staked fee))
      (seed-portion (/ amount-after-fee u2))
      (reward-portion (/ amount-after-fee u2))
      (crops-grown (/ (* (min seed-portion reward-portion) total-crops) (max seed-reserve reward-reserve)))
      (farmer-current-stake (default-to u0 (get stake-amount (map-get? farmer-stakes { farmer: tx-sender, plot-id: plot-id }))))
      (current-harvest-count (var-get total-harvests))
    )
      (asserts! (>= crops-grown min-crops-out) err-slippage-exceeded)
      
      (map-set farming-plots
        { plot-id: plot-id }
        (merge plot {
          seed-reserve: (+ seed-reserve seed-portion),
          reward-reserve: (+ reward-reserve reward-portion),
          total-crops: (+ total-crops crops-grown)
        })
      )
      
      (map-set farmer-stakes
        { farmer: tx-sender, plot-id: plot-id }
        { stake-amount: (+ farmer-current-stake crops-grown) }
      )
      
      (map-set harvest-history
        { harvest-id: current-harvest-count }
        {
          farmer: tx-sender,
          plot-id: plot-id,
          amount-staked: amount-staked,
          crops-earned: crops-grown,
          timestamp: stacks-block-height
        }
      )
      
      (var-set total-harvests (+ current-harvest-count u1))
      
      (ok crops-grown)
    )
  )
)

(define-public (harvest-and-exit (plot-id uint) (crops-to-harvest uint) (min-amount-out uint))
  (let (
    (plot (unwrap! (map-get? farming-plots { plot-id: plot-id }) err-farm-not-found))
    (farmer-stake-data (unwrap! (map-get? farmer-stakes { farmer: tx-sender, plot-id: plot-id }) err-insufficient-balance))
    (farmer-stake (get stake-amount farmer-stake-data))
    (total-crops (get total-crops plot))
    (seed-reserve (get seed-reserve plot))
    (reward-reserve (get reward-reserve plot))
  )
    (asserts! (not (var-get contract-paused)) err-not-initialized)
    (asserts! (get active plot) err-farm-not-found)
    (asserts! (> crops-to-harvest u0) err-invalid-amount)
    (asserts! (>= farmer-stake crops-to-harvest) err-insufficient-balance)
    
    (let (
      (seed-out (/ (* crops-to-harvest seed-reserve) total-crops))
      (reward-out (/ (* crops-to-harvest reward-reserve) total-crops))
      (total-amount-out (+ seed-out reward-out))
    )
      (asserts! (>= total-amount-out min-amount-out) err-slippage-exceeded)
      
      (map-set farming-plots
        { plot-id: plot-id }
        (merge plot {
          seed-reserve: (- seed-reserve seed-out),
          reward-reserve: (- reward-reserve reward-out),
          total-crops: (- total-crops crops-to-harvest)
        })
      )
      
      (map-set farmer-stakes
        { farmer: tx-sender, plot-id: plot-id }
        { stake-amount: (- farmer-stake crops-to-harvest) }
      )
      
      (ok total-amount-out)
    )
  )
)

;; Admin functions
(define-public (set-harvest-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-amount)
    (var-set harvest-fee-rate new-fee)
    (ok true)
  )
)

(define-public (set-vault (new-vault principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set vault new-vault)
    (ok true)
  )
)

(define-public (toggle-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

(define-public (deactivate-farm-plot (plot-id uint))
  (let (
    (plot (unwrap! (map-get? farming-plots { plot-id: plot-id }) err-farm-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set farming-plots
      { plot-id: plot-id }
      (merge plot { active: false })
    ))
  )
)