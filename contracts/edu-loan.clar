;; EduLoan - Student Loan NFT System
;; A smart contract for tokenizing student loans as NFTs with repayment tracking

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_LOAN_NOT_FOUND (err u404))
(define-constant ERR_INVALID_AMOUNT (err u400))
(define-constant ERR_LOAN_COMPLETED (err u402))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u403))
(define-constant ERR_LOAN_DEFAULTED (err u405))
(define-constant ERR_INVALID_RATE (err u406))
(define-constant ERR_INVALID_TERM (err u407))
(define-constant LOAN_STATUS_ACTIVE u1)
(define-constant LOAN_STATUS_COMPLETED u2)
(define-constant LOAN_STATUS_DEFAULTED u3)
(define-constant INTEREST_RATE_BASIS_POINTS u10000) ;; 100.00%
(define-constant SECONDS_PER_MONTH u2628000) ;; Approximate seconds in a month
(define-constant MIN_PAYMENT_PERCENTAGE u500) ;; 5% minimum payment

;; Data Variables
(define-data-var loan-id-nonce uint u0)
(define-data-var contract-uri (string-ascii 256) "https://api.eduloan.com/metadata/")

;; NFT Definition
(define-non-fungible-token edu-loan-nft uint)

;; Data Maps
(define-map loans uint {
  principal-amount: uint,
  interest-rate: uint, ;; In basis points (e.g., 500 = 5%)
  term-months: uint,
  borrower: principal,
  lender: principal,
  creation-time: uint,
  last-payment-time: uint,
  total-paid: uint,
  remaining-balance: uint,
  status: uint,
  monthly-payment: uint
})

(define-map borrower-profiles principal {
  total-loans: uint,
  active-loans: uint,
  completed-loans: uint,
  defaulted-loans: uint,
  total-borrowed: uint,
  total-repaid: uint,
  credit-score: uint ;; Out of 850
})

(define-map payment-history { loan-id: uint, payment-number: uint } {
  amount: uint,
  timestamp: uint,
  remaining-balance: uint,
  interest-portion: uint,
  principal-portion: uint
})

(define-map loan-payment-counts uint uint)

;; Private Functions

;; Calculate compound interest for a given period
(define-private (calculate-compound-interest (principal uint) (rate uint) (months uint))
  (let (
    (monthly-rate (/ rate (* u12 INTEREST_RATE_BASIS_POINTS)))
  )
    ;; Simple approximation of compound interest: P * (1 + r*n)
    ;; For simplicity, using linear approximation for small rates
    (+ principal (/ (* principal rate months) (* u12 INTEREST_RATE_BASIS_POINTS)))
  )
)

;; Calculate monthly payment using simplified amortization
(define-private (calculate-monthly-payment (principal uint) (rate uint) (months uint))
  (let (
    (total-amount (calculate-compound-interest principal rate months))
  )
    (/ total-amount months)
  )
)

;; Calculate current balance with accrued interest
(define-private (calculate-current-balance (loan-id uint))
  (match (map-get? loans loan-id)
    loan-data
    (let (
      (time-elapsed (- stacks-block-height (get creation-time loan-data)))
      (months-elapsed (/ time-elapsed SECONDS_PER_MONTH))
      (accrued-interest (/ (* (get remaining-balance loan-data) (get interest-rate loan-data) months-elapsed)
                          (* u12 INTEREST_RATE_BASIS_POINTS)))
    )
      (+ (get remaining-balance loan-data) accrued-interest)
    )
    u0
  )
)

;; Update borrower credit score based on payment history
(define-private (update-credit-score (borrower principal) (on-time bool))
  (let (
    (profile (default-to 
      { total-loans: u0, active-loans: u0, completed-loans: u0, defaulted-loans: u0,
        total-borrowed: u0, total-repaid: u0, credit-score: u650 }
      (map-get? borrower-profiles borrower)
    ))
    (score-adjustment (if on-time u5 (- u0 u10)))
    (current-score (get credit-score profile))
    (new-score (if on-time
                   (if (> (+ current-score score-adjustment) u850)
                       u850
                       (+ current-score score-adjustment))
                   (if (< current-score u10)
                       u300
                       (- current-score u10))))
  )
    (map-set borrower-profiles borrower 
      (merge profile { credit-score: new-score })
    )
  )
)

;; Validate loan parameters
(define-private (validate-loan-params (principal-amount uint) (interest-rate uint) (term-months uint))
  (and 
    (> principal-amount u0)
    (and (> interest-rate u0) (<= interest-rate u2000)) ;; Max 20% interest
    (and (>= term-months u12) (<= term-months u120)) ;; 1-10 years
  )
)

;; Public Functions

;; Create a new student loan NFT
(define-public (create-loan (principal-amount uint) (interest-rate uint) (term-months uint) (borrower principal))
  (let (
    (loan-id (+ (var-get loan-id-nonce) u1))
    (monthly-payment (calculate-monthly-payment principal-amount interest-rate term-months))
    (lender tx-sender)
  )
    (asserts! (validate-loan-params principal-amount interest-rate term-months) ERR_INVALID_AMOUNT)
    
    ;; Mint the NFT to the lender
    (try! (nft-mint? edu-loan-nft loan-id lender))
    
    ;; Store loan details
    (map-set loans loan-id {
      principal-amount: principal-amount,
      interest-rate: interest-rate,
      term-months: term-months,
      borrower: borrower,
      lender: lender,
      creation-time: stacks-block-height,
      last-payment-time: stacks-block-height,
      total-paid: u0,
      remaining-balance: principal-amount,
      status: LOAN_STATUS_ACTIVE,
      monthly-payment: monthly-payment
    })
    
    ;; Initialize payment counter
    (map-set loan-payment-counts loan-id u0)
    
    ;; Update borrower profile
    (let (
      (profile (default-to 
        { total-loans: u0, active-loans: u0, completed-loans: u0, defaulted-loans: u0,
          total-borrowed: u0, total-repaid: u0, credit-score: u650 }
        (map-get? borrower-profiles borrower)
      ))
    )
      (map-set borrower-profiles borrower {
        total-loans: (+ (get total-loans profile) u1),
        active-loans: (+ (get active-loans profile) u1),
        completed-loans: (get completed-loans profile),
        defaulted-loans: (get defaulted-loans profile),
        total-borrowed: (+ (get total-borrowed profile) principal-amount),
        total-repaid: (get total-repaid profile),
        credit-score: (get credit-score profile)
      })
    )
    
    (var-set loan-id-nonce loan-id)
    (ok loan-id)
  )
)

;; Make a payment on a loan
(define-public (make-payment (loan-id uint) (payment-amount uint))
  (match (map-get? loans loan-id)
    loan-data
    (let (
      (borrower (get borrower loan-data))
      (current-balance (get remaining-balance loan-data))
      (payment-count (default-to u0 (map-get? loan-payment-counts loan-id)))
      (min-payment (/ (* current-balance MIN_PAYMENT_PERCENTAGE) INTEREST_RATE_BASIS_POINTS))
      (interest-portion (/ (* current-balance (get interest-rate loan-data)) 
                          (* u12 INTEREST_RATE_BASIS_POINTS)))
      (principal-portion (if (> payment-amount interest-portion)
                           (- payment-amount interest-portion)
                           u0))
      (new-balance (if (>= payment-amount current-balance)
                     u0
                     (- current-balance principal-portion)))
      (new-status (if (is-eq new-balance u0) LOAN_STATUS_COMPLETED LOAN_STATUS_ACTIVE))
    )
      (asserts! (is-eq tx-sender borrower) ERR_NOT_AUTHORIZED)
      (asserts! (is-eq (get status loan-data) LOAN_STATUS_ACTIVE) ERR_LOAN_COMPLETED)
      (asserts! (> payment-amount u0) ERR_INVALID_AMOUNT)
      (asserts! (>= payment-amount min-payment) ERR_INSUFFICIENT_PAYMENT)
      
      ;; Record payment in history
      (map-set payment-history { loan-id: loan-id, payment-number: (+ payment-count u1) } {
        amount: payment-amount,
        timestamp: stacks-block-height,
        remaining-balance: new-balance,
        interest-portion: interest-portion,
        principal-portion: principal-portion
      })
      
      ;; Update loan data
      (map-set loans loan-id (merge loan-data {
        last-payment-time: stacks-block-height,
        total-paid: (+ (get total-paid loan-data) payment-amount),
        remaining-balance: new-balance,
        status: new-status
      }))
      
      ;; Update payment count
      (map-set loan-payment-counts loan-id (+ payment-count u1))
      
      ;; Update borrower profile
      (let (
        (profile (unwrap-panic (map-get? borrower-profiles borrower)))
      )
        (if (is-eq new-status LOAN_STATUS_COMPLETED)
          (map-set borrower-profiles borrower (merge profile {
            active-loans: (- (get active-loans profile) u1),
            completed-loans: (+ (get completed-loans profile) u1),
            total-repaid: (+ (get total-repaid profile) payment-amount)
          }))
          (map-set borrower-profiles borrower (merge profile {
            total-repaid: (+ (get total-repaid profile) payment-amount)
          }))
        )
      )
      
      ;; Update credit score (on-time if payment >= minimum)
      (update-credit-score borrower true)
      
      (ok { payment-amount: payment-amount, new-balance: new-balance, status: new-status })
    )
    ERR_LOAN_NOT_FOUND
  )
)

;; Transfer loan ownership (NFT transfer)
(define-public (transfer-loan (loan-id uint) (new-owner principal))
  (match (nft-get-owner? edu-loan-nft loan-id)
    current-owner
    (begin
      (asserts! (is-eq tx-sender current-owner) ERR_NOT_AUTHORIZED)
      (try! (nft-transfer? edu-loan-nft loan-id current-owner new-owner))
      
      ;; Update lender in loan data
      (match (map-get? loans loan-id)
        loan-data
        (begin
          (map-set loans loan-id (merge loan-data { lender: new-owner }))
          (ok true)
        )
        ERR_LOAN_NOT_FOUND
      )
    )
    ERR_LOAN_NOT_FOUND
  )
)

;; Mark loan as defaulted (lender can call this after missed payments)
(define-public (mark-loan-defaulted (loan-id uint))
  (match (map-get? loans loan-id)
    loan-data
    (let (
      (lender (get lender loan-data))
      (borrower (get borrower loan-data))
      (months-since-payment (/ (- stacks-block-height (get last-payment-time loan-data)) SECONDS_PER_MONTH))
    )
      (asserts! (is-eq tx-sender lender) ERR_NOT_AUTHORIZED)
      (asserts! (is-eq (get status loan-data) LOAN_STATUS_ACTIVE) ERR_LOAN_COMPLETED)
      (asserts! (>= months-since-payment u3) ERR_NOT_AUTHORIZED) ;; 3 months without payment
      
      ;; Update loan status
      (map-set loans loan-id (merge loan-data { status: LOAN_STATUS_DEFAULTED }))
      
      ;; Update borrower profile
      (let (
        (profile (unwrap-panic (map-get? borrower-profiles borrower)))
      )
        (map-set borrower-profiles borrower (merge profile {
          active-loans: (- (get active-loans profile) u1),
          defaulted-loans: (+ (get defaulted-loans profile) u1)
        }))
      )
      
      ;; Severely impact credit score
      (update-credit-score borrower false)
      (update-credit-score borrower false)
      (update-credit-score borrower false)
      
      (ok true)
    )
    ERR_LOAN_NOT_FOUND
  )
)

;; Transfer NFT (SIP-009 compatible)
(define-public (transfer (token-id uint) (sender principal) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender sender) ERR_NOT_AUTHORIZED)
    (try! (nft-transfer? edu-loan-nft token-id sender recipient))
    
    ;; Update lender in loan data if loan exists
    (match (map-get? loans token-id)
      loan-data
      (map-set loans token-id (merge loan-data { lender: recipient }))
      true ;; Token exists but no loan data (shouldn't happen normally)
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get loan details
(define-read-only (get-loan-details (loan-id uint))
  (map-get? loans loan-id)
)

;; Get borrower profile
(define-read-only (get-borrower-profile (borrower principal))
  (map-get? borrower-profiles borrower)
)

;; Get payment history for a loan
(define-read-only (get-payment-history (loan-id uint) (payment-number uint))
  (map-get? payment-history { loan-id: loan-id, payment-number: payment-number })
)

;; Get total number of payments made on a loan
(define-read-only (get-payment-count (loan-id uint))
  (default-to u0 (map-get? loan-payment-counts loan-id))
)

;; Calculate current amount due (with interest)
(define-read-only (get-current-amount-due (loan-id uint))
  (calculate-current-balance loan-id)
)

;; Get next loan ID
(define-read-only (get-next-loan-id)
  (+ (var-get loan-id-nonce) u1)
)

;; Get NFT owner
(define-read-only (get-owner (token-id uint))
  (ok (nft-get-owner? edu-loan-nft token-id))
)

;; Get token URI
(define-read-only (get-token-uri (token-id uint))
  (ok (some (concat (var-get contract-uri) (uint-to-ascii token-id))))
)

;; Get last token ID
(define-read-only (get-last-token-id)
  (ok (var-get loan-id-nonce))
)

;; Get minimum payment required for a loan
(define-read-only (get-minimum-payment (loan-id uint))
  (match (map-get? loans loan-id)
    loan-data
    (let (
      (current-balance (get remaining-balance loan-data))
    )
      (ok (/ (* current-balance MIN_PAYMENT_PERCENTAGE) INTEREST_RATE_BASIS_POINTS))
    )
    ERR_LOAN_NOT_FOUND
  )
)

;; Check if a loan is overdue
(define-read-only (is-loan-overdue (loan-id uint))
  (match (map-get? loans loan-id)
    loan-data
    (let (
      (months-since-payment (/ (- stacks-block-height (get last-payment-time loan-data)) SECONDS_PER_MONTH))
    )
      (ok (and 
        (is-eq (get status loan-data) LOAN_STATUS_ACTIVE)
        (>= months-since-payment u2) ;; Overdue after 2 months
      ))
    )
    ERR_LOAN_NOT_FOUND
  )
)

;; Get loan statistics for a borrower
(define-read-only (get-borrower-loan-stats (borrower principal))
  (let (
    (profile (default-to 
      { total-loans: u0, active-loans: u0, completed-loans: u0, defaulted-loans: u0,
        total-borrowed: u0, total-repaid: u0, credit-score: u650 }
      (map-get? borrower-profiles borrower)
    ))
  )
    (ok {
      total-loans: (get total-loans profile),
      active-loans: (get active-loans profile),
      completed-loans: (get completed-loans profile),
      defaulted-loans: (get defaulted-loans profile),
      repayment-rate: (if (> (get total-borrowed profile) u0)
                        (/ (* (get total-repaid profile) u100) (get total-borrowed profile))
                        u0),
      credit-score: (get credit-score profile)
    })
  )
)

;; Admin functions

;; Update contract URI (only contract owner)
(define-public (set-contract-uri (new-uri (string-ascii 256)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set contract-uri new-uri)
    (ok true)
  )
)

;; Helper function to convert uint to ascii (simplified)
(define-private (uint-to-ascii (value uint))
  (if (<= value u9)
    (unwrap-panic (element-at "0123456789" value))
    "0" ;; Simplified - in production would need full conversion
  )
)
