(define-constant ERR-NOT-AUTHORIZED (err u401))
(define-constant ERR-CONSULTATION-NOT-FOUND (err u404))
(define-constant ERR-INVALID-AMOUNT (err u400))
(define-constant ERR-CONSULTATION-COMPLETED (err u409))
(define-constant ERR-CONSULTATION-EXPIRED (err u410))
(define-constant ERR-INSUFFICIENT-FUNDS (err u402))
(define-constant ERR-ALREADY-CONFIRMED (err u411))
(define-constant ERR-TIMEOUT-NOT-REACHED (err u412))

(define-constant ERR-INVALID-RATING (err u413))
(define-constant ERR-ALREADY-RATED (err u414))
(define-constant ERR-CANNOT-RATE-INCOMPLETE (err u415))

(define-constant ERR-DISPUTE-WINDOW-CLOSED (err u416))
(define-constant ERR-DISPUTE-ALREADY-EXISTS (err u417))
(define-constant ERR-DISPUTE-NOT-FOUND (err u418))

(define-data-var dispute-grace-period uint u72)

(define-constant CONTRACT-OWNER tx-sender)
(define-constant CONSULTATION-TIMEOUT u144)


(define-constant ERR-ALREADY-VERIFIED (err u419))
(define-constant ERR-VERIFICATION-NOT-REQUIRED (err u420))
(define-constant ERR-PENDING-VERIFICATION (err u421))

(define-data-var next-consultation-id uint u1)

(define-map consultations
  { consultation-id: uint }
  {
    patient: principal,
    doctor: principal,
    amount: uint,
    created-at: uint,
    status: (string-ascii 20),
    confirmed-at: (optional uint)
  }
)

(define-map doctor-balances principal uint)

(define-read-only (get-consultation (consultation-id uint))
  (map-get? consultations { consultation-id: consultation-id })
)

(define-read-only (get-doctor-balance (doctor principal))
  (default-to u0 (map-get? doctor-balances doctor))
)

(define-read-only (get-next-consultation-id)
  (var-get next-consultation-id)
)

(define-read-only (is-consultation-expired (consultation-id uint))
  (match (get-consultation consultation-id)
    consultation-data
      (let ((created-at (get created-at consultation-data)))
        (> stacks-block-height (+ created-at CONSULTATION-TIMEOUT)))
    false
  )
)

(define-public (create-consultation (doctor principal) (amount uint))
  (let
    (
      (consultation-id (var-get next-consultation-id))
      (current-block stacks-block-height)
    )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set consultations 
      { consultation-id: consultation-id }
      {
        patient: tx-sender,
        doctor: doctor,
        amount: amount,
        created-at: current-block,
        status: "pending",
        confirmed-at: none
      }
    )
    
    (var-set next-consultation-id (+ consultation-id u1))
    (ok consultation-id)
  )
)

(define-public (confirm-consultation (consultation-id uint))
  (let
    (
      (consultation-data (unwrap! (get-consultation consultation-id) ERR-CONSULTATION-NOT-FOUND))
      (doctor (get doctor consultation-data))
      (amount (get amount consultation-data))
      (status (get status consultation-data))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender doctor) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq status "pending") ERR-CONSULTATION-COMPLETED)
    (asserts! (not (is-consultation-expired consultation-id)) ERR-CONSULTATION-EXPIRED)
    
    (map-set consultations 
      { consultation-id: consultation-id }
      (merge consultation-data {
        status: "completed",
        confirmed-at: (some current-block)
      })
    )
    
    (map-set doctor-balances 
      doctor 
      (+ (get-doctor-balance doctor) amount)
    )
    
    (ok true)
  )
)

(define-public (withdraw-earnings)
  (let
    (
      (balance (get-doctor-balance tx-sender))
    )
    (asserts! (> balance u0) ERR-INSUFFICIENT-FUNDS)
    
    (map-set doctor-balances tx-sender u0)
    (try! (as-contract (stx-transfer? balance tx-sender tx-sender)))
    
    (ok balance)
  )
)

(define-public (refund-consultation (consultation-id uint))
  (let
    (
      (consultation-data (unwrap! (get-consultation consultation-id) ERR-CONSULTATION-NOT-FOUND))
      (patient (get patient consultation-data))
      (amount (get amount consultation-data))
      (status (get status consultation-data))
    )
    (asserts! (or (is-eq tx-sender patient) (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq status "pending") ERR-CONSULTATION-COMPLETED)
    (asserts! (is-consultation-expired consultation-id) ERR-TIMEOUT-NOT-REACHED)
    
    (map-set consultations 
      { consultation-id: consultation-id }
      (merge consultation-data { status: "refunded" })
    )
    
    (try! (as-contract (stx-transfer? amount tx-sender patient)))
    (ok true)
  )
)

(define-public (cancel-consultation (consultation-id uint))
  (let
    (
      (consultation-data (unwrap! (get-consultation consultation-id) ERR-CONSULTATION-NOT-FOUND))
      (patient (get patient consultation-data))
      (amount (get amount consultation-data))
      (status (get status consultation-data))
      (created-at (get created-at consultation-data))
    )
    (asserts! (is-eq tx-sender patient) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq status "pending") ERR-CONSULTATION-COMPLETED)
    (asserts! (< (- stacks-block-height created-at) u10) ERR-TIMEOUT-NOT-REACHED)
    
    (map-set consultations 
      { consultation-id: consultation-id }
      (merge consultation-data { status: "cancelled" })
    )
    
    (try! (as-contract (stx-transfer? amount tx-sender patient)))
    (ok true)
  )
)

(define-public (emergency-refund (consultation-id uint))
  (let
    (
      (consultation-data (unwrap! (get-consultation consultation-id) ERR-CONSULTATION-NOT-FOUND))
      (patient (get patient consultation-data))
      (amount (get amount consultation-data))
      (status (get status consultation-data))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq status "pending") ERR-CONSULTATION-COMPLETED)
    
    (map-set consultations 
      { consultation-id: consultation-id }
      (merge consultation-data { status: "emergency-refunded" })
    )
    
    (try! (as-contract (stx-transfer? amount tx-sender patient)))
    (ok true)
  )
)


(define-map doctor-ratings principal { total-rating: uint, consultation-count: uint })
(define-map consultation-ratings { consultation-id: uint } { rating: uint, rated-by: principal })

(define-read-only (get-doctor-reputation (doctor principal))
  (match (map-get? doctor-ratings doctor)
    rating-data
      (let 
        ((total-rating (get total-rating rating-data))
         (count (get consultation-count rating-data)))
        (if (> count u0)
          (some { average-rating: (/ total-rating count), total-consultations: count })
          none))
    none))

(define-read-only (get-consultation-rating (consultation-id uint))
  (map-get? consultation-ratings { consultation-id: consultation-id }))

(define-public (rate-consultation (consultation-id uint) (rating uint))
  (let
    ((consultation-data (unwrap! (get-consultation consultation-id) ERR-CONSULTATION-NOT-FOUND))
     (patient (get patient consultation-data))
     (doctor (get doctor consultation-data))
     (status (get status consultation-data))
     (current-doctor-rating (default-to { total-rating: u0, consultation-count: u0 } 
                              (map-get? doctor-ratings doctor))))
    
    (asserts! (is-eq tx-sender patient) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq status "completed") ERR-CANNOT-RATE-INCOMPLETE)
    (asserts! (and (>= rating u1) (<= rating u5)) ERR-INVALID-RATING)
    (asserts! (is-none (get-consultation-rating consultation-id)) ERR-ALREADY-RATED)
    
    (map-set consultation-ratings 
      { consultation-id: consultation-id }
      { rating: rating, rated-by: patient })
    
    (map-set doctor-ratings 
      doctor
      { total-rating: (+ (get total-rating current-doctor-rating) rating),
        consultation-count: (+ (get consultation-count current-doctor-rating) u1) })
    
    (ok true)))

(define-map consultation-disputes 
  { consultation-id: uint }
  { 
    raised-by: principal,
    raised-at: uint,
    reason: (string-ascii 100),
    status: (string-ascii 20)
  }
)

(define-map dispute-resolutions
  { consultation-id: uint }
  { 
    resolved-at: uint,
    refund-percentage: uint,
    resolved-by: principal
  }
)

(define-read-only (get-dispute-status (consultation-id uint))
  (map-get? consultation-disputes { consultation-id: consultation-id })
)

(define-read-only (get-dispute-resolution (consultation-id uint))
  (map-get? dispute-resolutions { consultation-id: consultation-id })
)

(define-public (raise-dispute (consultation-id uint) (reason (string-ascii 100)))
  (let
    (
      (consultation-data (unwrap! (get-consultation consultation-id) ERR-CONSULTATION-NOT-FOUND))
      (patient (get patient consultation-data))
      (status (get status consultation-data))
      (confirmed-at-opt (get confirmed-at consultation-data))
      (confirmed-at (unwrap! confirmed-at-opt ERR-CANNOT-RATE-INCOMPLETE))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender patient) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq status "completed") ERR-CANNOT-RATE-INCOMPLETE)
    (asserts! (<= (- current-block confirmed-at) (var-get dispute-grace-period)) ERR-DISPUTE-WINDOW-CLOSED)
    (asserts! (is-none (get-dispute-status consultation-id)) ERR-DISPUTE-ALREADY-EXISTS)
    
    (map-set consultation-disputes
      { consultation-id: consultation-id }
      {
        raised-by: patient,
        raised-at: current-block,
        reason: reason,
        status: "pending"
      }
    )
    (ok true)
  )
)

(define-public (resolve-dispute (consultation-id uint) (refund-percentage uint))
  (let
    (
      (consultation-data (unwrap! (get-consultation consultation-id) ERR-CONSULTATION-NOT-FOUND))
      (dispute-data (unwrap! (get-dispute-status consultation-id) ERR-DISPUTE-NOT-FOUND))
      (patient (get patient consultation-data))
      (doctor (get doctor consultation-data))
      (amount (get amount consultation-data))
      (dispute-status (get status dispute-data))
      (refund-amount (/ (* amount refund-percentage) u100))
      (doctor-amount (- amount refund-amount))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq dispute-status "pending") ERR-ALREADY-CONFIRMED)
    (asserts! (<= refund-percentage u100) ERR-INVALID-AMOUNT)
    
    (map-set consultation-disputes
      { consultation-id: consultation-id }
      (merge dispute-data { status: "resolved" })
    )
    
    (map-set dispute-resolutions
      { consultation-id: consultation-id }
      {
        resolved-at: stacks-block-height,
        refund-percentage: refund-percentage,
        resolved-by: tx-sender
      }
    )
    
    (map-set doctor-balances doctor (- (get-doctor-balance doctor) refund-amount))
    (try! (as-contract (stx-transfer? refund-amount tx-sender patient)))
    
    (ok { refund-amount: refund-amount, doctor-amount: doctor-amount })
  )
)

(define-map consultation-verifiers 
  { consultation-id: uint }
  { verifier: principal, requires-verification: bool }
)

(define-map verification-approvals
  { consultation-id: uint }
  { 
    patient-approved: bool,
    verifier-approved: bool,
    patient-approved-at: (optional uint),
    verifier-approved-at: (optional uint)
  }
)

(define-read-only (get-verifier-info (consultation-id uint))
  (map-get? consultation-verifiers { consultation-id: consultation-id })
)

(define-read-only (get-approval-status (consultation-id uint))
  (map-get? verification-approvals { consultation-id: consultation-id })
)

(define-read-only (is-fully-approved (consultation-id uint))
  (match (get-approval-status consultation-id)
    approval-data
      (and (get patient-approved approval-data)
           (get verifier-approved approval-data))
    false
  )
)

(define-public (set-consultation-verifier (consultation-id uint) (verifier principal))
  (let
    ((consultation-data (unwrap! (get-consultation consultation-id) ERR-CONSULTATION-NOT-FOUND))
     (patient (get patient consultation-data))
     (status (get status consultation-data)))
    
    (asserts! (is-eq tx-sender patient) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq status "pending") ERR-CONSULTATION-COMPLETED)
    (asserts! (is-none (get-verifier-info consultation-id)) ERR-ALREADY-VERIFIED)
    
    (map-set consultation-verifiers
      { consultation-id: consultation-id }
      { verifier: verifier, requires-verification: true }
    )
    
    (map-set verification-approvals
      { consultation-id: consultation-id }
      { 
        patient-approved: false,
        verifier-approved: false,
        patient-approved-at: none,
        verifier-approved-at: none
      }
    )
    (ok true)
  )
)

(define-public (approve-consultation-payment (consultation-id uint))
  (let
    ((consultation-data (unwrap! (get-consultation consultation-id) ERR-CONSULTATION-NOT-FOUND))
     (verifier-info (unwrap! (get-verifier-info consultation-id) ERR-VERIFICATION-NOT-REQUIRED))
     (approval-data (unwrap! (get-approval-status consultation-id) ERR-VERIFICATION-NOT-REQUIRED))
     (patient (get patient consultation-data))
     (verifier (get verifier verifier-info))
     (status (get status consultation-data)))
    
    (asserts! (is-eq status "completed") ERR-CANNOT-RATE-INCOMPLETE)
    (asserts! (or (is-eq tx-sender patient) (is-eq tx-sender verifier)) ERR-NOT-AUTHORIZED)
    
    (if (is-eq tx-sender patient)
      (begin
        (asserts! (not (get patient-approved approval-data)) ERR-ALREADY-VERIFIED)
        (map-set verification-approvals
          { consultation-id: consultation-id }
          (merge approval-data { 
            patient-approved: true,
            patient-approved-at: (some stacks-block-height)
          })
        )
      )
      (begin
        (asserts! (not (get verifier-approved approval-data)) ERR-ALREADY-VERIFIED)
        (map-set verification-approvals
          { consultation-id: consultation-id }
          (merge approval-data { 
            verifier-approved: true,
            verifier-approved-at: (some stacks-block-height)
          })
        )
      )
    )
    (ok true)
  )
)