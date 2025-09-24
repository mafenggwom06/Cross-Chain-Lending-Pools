(define-constant ERR-INSUFFICIENT-BALANCE (err u100))
(define-constant ERR-LOAN-NOT-FOUND (err u101))
(define-constant ERR-UNAUTHORIZED (err u102))
(define-constant ERR-LOAN-ALREADY-REPAID (err u103))
(define-constant ERR-INSUFFICIENT-COLLATERAL (err u104))
(define-constant ERR-INVALID-CHAIN (err u105))
(define-constant ERR-LOAN-EXPIRED (err u106))
(define-constant ERR-POOL-NOT-FOUND (err u107))
(define-constant ERR-INVALID-AMOUNT (err u108))

(define-constant CONTRACT-OWNER tx-sender)
(define-constant COLLATERAL-RATIO u150)
(define-constant LIQUIDATION-THRESHOLD u125)
(define-constant INTEREST-RATE u5)

(define-data-var loan-id-counter uint u0)
(define-data-var pool-id-counter uint u0)

(define-map lending-pools
  uint
  {
    chain-id: (string-ascii 20),
    total-deposits: uint,
    total-borrowed: uint,
    interest-rate: uint,
    active: bool
  }
)

(define-map loans
  uint
  {
    borrower: principal,
    collateral-amount: uint,
    borrowed-amount: uint,
    collateral-chain: (string-ascii 20),
    borrow-chain: (string-ascii 20),
    interest-rate: uint,
    created-at: uint,
    due-date: uint,
    repaid: bool,
    liquidated: bool
  }
)

(define-map user-balances
  {user: principal, chain-id: (string-ascii 20)}
  uint
)

(define-map pool-deposits
  {user: principal, pool-id: uint}
  uint
)

(define-map chain-validators
  (string-ascii 20)
  {
    validator: principal,
    active: bool
  }
)

(define-public (create-lending-pool (chain-id (string-ascii 20)))
  (let
    (
      (new-pool-id (+ (var-get pool-id-counter) u1))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set lending-pools new-pool-id
      {
        chain-id: chain-id,
        total-deposits: u0,
        total-borrowed: u0,
        interest-rate: INTEREST-RATE,
        active: true
      }
    )
    (var-set pool-id-counter new-pool-id)
    (ok new-pool-id)
  )
)

(define-public (deposit-to-pool (pool-id uint) (amount uint))
  (let
    (
      (pool (unwrap! (map-get? lending-pools pool-id) ERR-POOL-NOT-FOUND))
      (current-deposit (default-to u0 (map-get? pool-deposits {user: tx-sender, pool-id: pool-id})))
    )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (get active pool) ERR-POOL-NOT-FOUND)
    
    (map-set pool-deposits {user: tx-sender, pool-id: pool-id} (+ current-deposit amount))
    (map-set lending-pools pool-id
      (merge pool {total-deposits: (+ (get total-deposits pool) amount)})
    )
    (ok true)
  )
)

(define-public (borrow-cross-chain 
  (collateral-amount uint)
  (borrow-amount uint)
  (collateral-chain (string-ascii 20))
  (borrow-chain (string-ascii 20))
  (duration uint)
)
  (let
    (
      (new-loan-id (+ (var-get loan-id-counter) u1))
      (due-date (+ block-height duration))
      (required-collateral (/ (* borrow-amount COLLATERAL-RATIO) u100))
    )
    (asserts! (> collateral-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (> borrow-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= collateral-amount required-collateral) ERR-INSUFFICIENT-COLLATERAL)
    (asserts! (not (is-eq collateral-chain borrow-chain)) ERR-INVALID-CHAIN)
    
    (map-set loans new-loan-id
      {
        borrower: tx-sender,
        collateral-amount: collateral-amount,
        borrowed-amount: borrow-amount,
        collateral-chain: collateral-chain,
        borrow-chain: borrow-chain,
        interest-rate: INTEREST-RATE,
        created-at: block-height,
        due-date: due-date,
        repaid: false,
        liquidated: false
      }
    )
    
    (var-set loan-id-counter new-loan-id)
    (ok new-loan-id)
  )
)

(define-public (repay-loan (loan-id uint) (repay-amount uint))
  (let
    (
      (loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
      (interest (/ (* (get borrowed-amount loan) (get interest-rate loan)) u100))
      (total-due (+ (get borrowed-amount loan) interest))
    )
    (asserts! (is-eq tx-sender (get borrower loan)) ERR-UNAUTHORIZED)
    (asserts! (not (get repaid loan)) ERR-LOAN-ALREADY-REPAID)
    (asserts! (>= repay-amount total-due) ERR-INSUFFICIENT-BALANCE)
    
    (map-set loans loan-id (merge loan {repaid: true}))
    (ok true)
  )
)

(define-public (liquidate-loan (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
      (current-ratio (/ (* (get collateral-amount loan) u100) (get borrowed-amount loan)))
    )
    (asserts! (not (get repaid loan)) ERR-LOAN-ALREADY-REPAID)
    (asserts! (or 
      (> block-height (get due-date loan))
      (< current-ratio LIQUIDATION-THRESHOLD)
    ) ERR-UNAUTHORIZED)
    
    (map-set loans loan-id (merge loan {liquidated: true}))
    (ok true)
  )
)

(define-public (set-chain-validator (chain-id (string-ascii 20)) (validator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set chain-validators chain-id {validator: validator, active: true})
    (ok true)
  )
)

(define-public (validate-cross-chain-tx (chain-id (string-ascii 20)) (tx-hash (string-ascii 64)) (amount uint))
  (let
    (
      (validator-info (unwrap! (map-get? chain-validators chain-id) ERR-INVALID-CHAIN))
    )
    (asserts! (is-eq tx-sender (get validator validator-info)) ERR-UNAUTHORIZED)
    (asserts! (get active validator-info) ERR-INVALID-CHAIN)
    (ok true)
  )
)

(define-public (withdraw-from-pool (pool-id uint) (amount uint))
  (let
    (
      (pool (unwrap! (map-get? lending-pools pool-id) ERR-POOL-NOT-FOUND))
      (user-deposit (default-to u0 (map-get? pool-deposits {user: tx-sender, pool-id: pool-id})))
      (available-liquidity (- (get total-deposits pool) (get total-borrowed pool)))
    )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= user-deposit amount) ERR-INSUFFICIENT-BALANCE)
    (asserts! (>= available-liquidity amount) ERR-INSUFFICIENT-BALANCE)
    
    (map-set pool-deposits {user: tx-sender, pool-id: pool-id} (- user-deposit amount))
    (map-set lending-pools pool-id
      (merge pool {total-deposits: (- (get total-deposits pool) amount)})
    )
    (ok true)
  )
)

(define-read-only (get-loan-info (loan-id uint))
  (map-get? loans loan-id)
)

(define-read-only (get-pool-info (pool-id uint))
  (map-get? lending-pools pool-id)
)

(define-read-only (get-user-deposit (user principal) (pool-id uint))
  (default-to u0 (map-get? pool-deposits {user: user, pool-id: pool-id}))
)

(define-read-only (calculate-interest (borrowed-amount uint) (interest-rate uint) (blocks-elapsed uint))
  (let
    (
      (annual-interest (/ (* borrowed-amount interest-rate) u100))
      (block-interest (/ annual-interest u52596))
    )
    (* block-interest blocks-elapsed)
  )
)

(define-read-only (get-loan-status (loan-id uint))
  (match (map-get? loans loan-id)
    loan
      (let
        (
          (current-ratio (/ (* (get collateral-amount loan) u100) (get borrowed-amount loan)))
          (is-expired (> block-height (get due-date loan)))
          (is-at-risk (< current-ratio LIQUIDATION-THRESHOLD))
        )
        (ok {
          exists: true,
          repaid: (get repaid loan),
          liquidated: (get liquidated loan),
          expired: is-expired,
          at-risk: is-at-risk,
          collateral-ratio: current-ratio
        })
      )
    (ok {exists: false, repaid: false, liquidated: false, expired: false, at-risk: false, collateral-ratio: u0})
  )
)

(define-read-only (get-pool-stats (pool-id uint))
  (match (map-get? lending-pools pool-id)
    pool
      (let
        (
          (utilization-rate (if (> (get total-deposits pool) u0)
            (/ (* (get total-borrowed pool) u100) (get total-deposits pool))
            u0
          ))
          (available-liquidity (- (get total-deposits pool) (get total-borrowed pool)))
        )
        (ok {
          exists: true,
          chain-id: (get chain-id pool),
          total-deposits: (get total-deposits pool),
          total-borrowed: (get total-borrowed pool),
          available-liquidity: available-liquidity,
          utilization-rate: utilization-rate,
          interest-rate: (get interest-rate pool),
          active: (get active pool)
        })
      )
    (ok {exists: false, chain-id: "", total-deposits: u0, total-borrowed: u0, available-liquidity: u0, utilization-rate: u0, interest-rate: u0, active: false})
  )
)