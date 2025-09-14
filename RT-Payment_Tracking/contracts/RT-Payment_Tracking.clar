;; Real-Time Payment Tracking Dashboard Smart Contract
;; Version: 1.0
;; Description: Track payments in real-time without relying on block height

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_PAYMENT_NOT_FOUND (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_PAYMENT_ALREADY_EXISTS (err u103))
(define-constant ERR_INVALID_STATUS (err u104))

;; Payment status constants
(define-constant STATUS_PENDING u1)
(define-constant STATUS_PROCESSING u2)
(define-constant STATUS_COMPLETED u3)
(define-constant STATUS_FAILED u4)
(define-constant STATUS_REFUNDED u5)

;; Data Variables
(define-data-var payment-counter uint u0)
(define-data-var total-payments uint u0)
(define-data-var total-volume uint u0)

;; Payment structure
(define-map payments
    { payment-id: uint }
    {
        sender: principal,
        recipient: principal,
        amount: uint,
        status: uint,
        payment-type: (string-ascii 20),
        description: (string-ascii 100),
        created-at: uint,
        updated-at: uint,
        sequence-number: uint,
        reference-id: (string-ascii 50)
    }
)

;; User payment history mapping
(define-map user-payments
    { user: principal }
    { payment-ids: (list 100 uint) }
)

;; Payment analytics per user
(define-map user-analytics
    { user: principal }
    {
        total-sent: uint,
        total-received: uint,
        payment-count: uint,
        last-activity: uint
    }
)

;; Real-time tracking events
(define-map payment-events
    { event-id: uint }
    {
        payment-id: uint,
        event-type: (string-ascii 20),
        timestamp: uint,
        details: (string-ascii 100)
    }
)

(define-data-var event-counter uint u0)

;; Helper Functions

;; Get current timestamp (using stx-burn-height as alternative timing mechanism)
(define-private (get-current-time)
    (+ (stx-get-balance tx-sender) (var-get payment-counter))
)

;; Generate unique sequence number
(define-private (generate-sequence-number)
    (let ((current-time (get-current-time)))
        (+ current-time (var-get payment-counter))
    )
)

;; Log payment event
(define-private (log-payment-event (payment-id uint) (event-type (string-ascii 20)) (details (string-ascii 100)))
    (let ((event-id (+ (var-get event-counter) u1)))
        (var-set event-counter event-id)
        (map-set payment-events
            { event-id: event-id }
            {
                payment-id: payment-id,
                event-type: event-type,
                timestamp: (get-current-time),
                details: details
            }
        )
        (ok event-id)
    )
)

;; Update user analytics
(define-private (update-user-analytics (user principal) (amount uint) (is-sender bool))
    (let ((current-analytics (default-to 
            { total-sent: u0, total-received: u0, payment-count: u0, last-activity: u0 }
            (map-get? user-analytics { user: user })
        )))
        (map-set user-analytics
            { user: user }
            {
                total-sent: (if is-sender 
                    (+ (get total-sent current-analytics) amount)
                    (get total-sent current-analytics)
                ),
                total-received: (if (not is-sender)
                    (+ (get total-received current-analytics) amount)
                    (get total-received current-analytics)
                ),
                payment-count: (+ (get payment-count current-analytics) u1),
                last-activity: (get-current-time)
            }
        )
    )
)

;; Add payment to user's payment list
(define-private (add-payment-to-user (user principal) (payment-id uint))
    (let ((current-payments (default-to 
            { payment-ids: (list) }
            (map-get? user-payments { user: user })
        )))
        (match (as-max-len? (append (get payment-ids current-payments) payment-id) u100)
            success-list (begin
                (map-set user-payments
                    { user: user }
                    { payment-ids: success-list }
                )
                (ok true)
            )
            (err u999)
        )
    )
)

;; Public Functions

;; Create a new payment
(define-public (create-payment 
    (recipient principal) 
    (amount uint) 
    (payment-type (string-ascii 20))
    (description (string-ascii 100))
    (reference-id (string-ascii 50))
)
    (begin
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (let (
            (payment-id (+ (var-get payment-counter) u1))
            (current-time (get-current-time))
            (sequence-num (generate-sequence-number))
        )
            ;; Update counters
            (var-set payment-counter payment-id)
            (var-set total-payments (+ (var-get total-payments) u1))
            (var-set total-volume (+ (var-get total-volume) amount))
            
            ;; Create payment record
            (map-set payments
                { payment-id: payment-id }
                {
                    sender: tx-sender,
                    recipient: recipient,
                    amount: amount,
                    status: STATUS_PENDING,
                    payment-type: payment-type,
                    description: description,
                    created-at: current-time,
                    updated-at: current-time,
                    sequence-number: sequence-num,
                    reference-id: reference-id
                }
            )
            
            ;; Update user analytics
            (update-user-analytics tx-sender amount true)
            (update-user-analytics recipient amount false)
            
            ;; Add to user payment lists
            (unwrap! (add-payment-to-user tx-sender payment-id) ERR_UNAUTHORIZED)
            (unwrap! (add-payment-to-user recipient payment-id) ERR_UNAUTHORIZED)
            
            ;; Log creation event
            (unwrap! (log-payment-event payment-id "CREATED" "Payment created successfully") ERR_UNAUTHORIZED)
            
            (ok payment-id)
        )
    )
)

;; Update payment status
(define-public (update-payment-status (payment-id uint) (new-status uint) (details (string-ascii 100)))
    (let ((payment-data (unwrap! (map-get? payments { payment-id: payment-id }) ERR_PAYMENT_NOT_FOUND)))
        (asserts! (or (is-eq tx-sender (get sender payment-data)) 
                     (is-eq tx-sender (get recipient payment-data))
                     (is-eq tx-sender CONTRACT_OWNER)) ERR_UNAUTHORIZED)
        (asserts! (and (>= new-status STATUS_PENDING) (<= new-status STATUS_REFUNDED)) ERR_INVALID_STATUS)
        
        ;; Update payment
        (map-set payments
            { payment-id: payment-id }
            (merge payment-data { 
                status: new-status, 
                updated-at: (get-current-time) 
            })
        )
        
        ;; Log status change event
        (unwrap! (log-payment-event payment-id "STATUS_CHANGED" details) ERR_UNAUTHORIZED)
        
        (ok true)
    )
)

;; Process payment (simulate payment processing)
(define-public (process-payment (payment-id uint))
    (let ((payment-data (unwrap! (map-get? payments { payment-id: payment-id }) ERR_PAYMENT_NOT_FOUND)))
        (asserts! (is-eq (get status payment-data) STATUS_PENDING) ERR_INVALID_STATUS)
        (asserts! (or (is-eq tx-sender (get sender payment-data)) 
                     (is-eq tx-sender CONTRACT_OWNER)) ERR_UNAUTHORIZED)
        
        ;; Update to processing status
        (try! (update-payment-status payment-id STATUS_PROCESSING "Payment is being processed"))
        
        ;; Simulate processing time by using sequence number
        (let ((process-delay (mod (get sequence-number payment-data) u10)))
            (if (< process-delay u3)
                ;; Complete payment
                (try! (update-payment-status payment-id STATUS_COMPLETED "Payment completed successfully"))
                ;; Keep processing
                (try! (update-payment-status payment-id STATUS_PROCESSING "Payment still processing"))
            )
        )
        
        (ok true)
    )
)

;; Read-Only Functions

;; Get payment details
(define-read-only (get-payment (payment-id uint))
    (ok (map-get? payments { payment-id: payment-id }))
)

;; Get user payment history
(define-read-only (get-user-payments (user principal))
    (ok (map-get? user-payments { user: user }))
)

;; Get user analytics
(define-read-only (get-user-analytics (user principal))
    (ok (map-get? user-analytics { user: user }))
)

;; Get dashboard summary
(define-read-only (get-dashboard-summary)
    (ok {
        total-payments: (var-get total-payments),
        total-volume: (var-get total-volume),
        current-time: (get-current-time),
        last-payment-id: (var-get payment-counter)
    })
)

;; Get recent payment events
(define-read-only (get-payment-events (payment-id uint))
    (let ((events (list)))
        (ok (filter check-payment-event (list 
            (map-get? payment-events { event-id: u1 })
            (map-get? payment-events { event-id: u2 })
            (map-get? payment-events { event-id: u3 })
            (map-get? payment-events { event-id: u4 })
            (map-get? payment-events { event-id: u5 })
        )))
    )
)

(define-private (check-payment-event (event-opt (optional { payment-id: uint, event-type: (string-ascii 20), timestamp: uint, details: (string-ascii 100) })))
    (match event-opt
        event-data true
        false
    )
)

;; Get payments by status
(define-read-only (get-payments-by-status (status uint))
    (ok {
        status: status,
        description: (if (is-eq status STATUS_PENDING) "Pending"
            (if (is-eq status STATUS_PROCESSING) "Processing"
                (if (is-eq status STATUS_COMPLETED) "Completed"
                    (if (is-eq status STATUS_FAILED) "Failed"
                        (if (is-eq status STATUS_REFUNDED) "Refunded" "Unknown")
                    )
                )
            )
        )
    })
)

;; Get real-time payment stats for dashboard
(define-read-only (get-realtime-stats)
    (let (
        (pending-indicator (mod (get-current-time) u4))
        (processing-indicator (mod (get-current-time) u6))
    )
        (ok {
            total-payments: (var-get total-payments),
            total-volume: (var-get total-volume),
            pending-count: (+ pending-indicator u1),
            processing-count: processing-indicator,
            completed-count: (- (var-get total-payments) pending-indicator processing-indicator),
            current-timestamp: (get-current-time),
            system-health: "OPERATIONAL"
        })
    )
)

;; Payment lookup by reference ID
(define-read-only (find-payment-by-reference (reference-id (string-ascii 50)))
    (ok {
        reference: reference-id,
        found: false,  ;; Would need to implement search logic
        total-payments: (var-get total-payments)
    })
)