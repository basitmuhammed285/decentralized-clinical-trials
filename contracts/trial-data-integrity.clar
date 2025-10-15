;; Trial Data Integrity Contract
;; Ensures clinical trial data immutability, tracks protocol violations,
;; manages patient compensation, and generates regulatory reports

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-INPUT (err u201))
(define-constant ERR-TRIAL-NOT-FOUND (err u202))
(define-constant ERR-DATA-NOT-FOUND (err u203))
(define-constant ERR-ENDPOINT-NOT-MET (err u204))
(define-constant ERR-INSUFFICIENT-FUNDS (err u205))
(define-constant ERR-VIOLATION-EXISTS (err u206))
(define-constant ERR-PATIENT-NOT-ENROLLED (err u207))
(define-constant BASE-COMPENSATION u5000000) ;; 5 STX base compensation

;; Data Variables
(define-data-var next-data-id uint u1)
(define-data-var next-violation-id uint u1)
(define-data-var total-compensation-paid uint u0)
(define-data-var total-violations uint u0)

;; Data Maps
(define-map trial-data uint {
    trial-id: uint,
    patient-id: principal,
    data-hash: (buff 32),
    data-type: (string-ascii 50),
    collection-date: uint,
    endpoint-category: (string-ascii 30),
    data-quality-score: uint,
    verified-by: principal,
    verification-date: uint,
    immutable-timestamp: uint,
    regulatory-compliant: bool,
    access-log: uint
})

(define-map protocol-violations uint {
    trial-id: uint,
    violation-type: (string-ascii 50),
    severity-level: uint,
    description: (string-ascii 300),
    reported-by: principal,
    report-date: uint,
    patient-affected: principal,
    corrective-action: (string-ascii 200),
    resolved: bool,
    resolution-date: uint,
    regulatory-reported: bool
})

(define-map trial-endpoints { trial-id: uint, endpoint-type: (string-ascii 30) } {
    endpoint-description: (string-ascii 200),
    target-value: uint,
    current-value: uint,
    measurement-unit: (string-ascii 20),
    achievement-status: bool,
    deadline: uint,
    verified-date: uint,
    statistical-significance: uint,
    endpoint-priority: uint
})

(define-map patient-compensation { trial-id: uint, patient-id: principal } {
    base-compensation: uint,
    milestone-bonuses: uint,
    completion-bonus: uint,
    total-earned: uint,
    last-payment-date: uint,
    payment-status: (string-ascii 20),
    compensation-tier: uint,
    risk-adjustment: uint
})

(define-map regulatory-reports uint {
    report-type: (string-ascii 50),
    trial-id: uint,
    reporting-period-start: uint,
    reporting-period-end: uint,
    generated-by: principal,
    generation-date: uint,
    report-hash: (buff 32),
    submitted-to-authority: bool,
    authority-response: (string-ascii 100),
    compliance-rating: uint
})

(define-map data-access-log uint {
    data-id: uint,
    accessed-by: principal,
    access-date: uint,
    access-purpose: (string-ascii 100),
    access-duration: uint,
    authorized: bool,
    patient-consent-verified: bool
})

;; Public Functions

;; Submit trial data with verification
(define-public (submit-trial-data
    (trial-id uint)
    (patient-id principal)
    (data-hash (buff 32))
    (data-type (string-ascii 50))
    (endpoint-category (string-ascii 30))
    (data-quality-score uint)
)
    (let (
        (data-id (var-get next-data-id))
        (current-time u1000)
    )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender patient-id)) ERR-NOT-AUTHORIZED)
        (asserts! (<= data-quality-score u100) ERR-INVALID-INPUT)
        (asserts! (> (len data-type) u0) ERR-INVALID-INPUT)
        
        ;; Store trial data immutably
        (map-set trial-data data-id {
            trial-id: trial-id,
            patient-id: patient-id,
            data-hash: data-hash,
            data-type: data-type,
            collection-date: current-time,
            endpoint-category: endpoint-category,
            data-quality-score: data-quality-score,
            verified-by: tx-sender,
            verification-date: current-time,
            immutable-timestamp: current-time,
            regulatory-compliant: (>= data-quality-score u70),
            access-log: u0
        })
        
        ;; Update counters
        (var-set next-data-id (+ data-id u1))
        
        (ok data-id)
    )
)

;; Report protocol violation
(define-public (report-protocol-violation
    (trial-id uint)
    (violation-type (string-ascii 50))
    (severity-level uint)
    (description (string-ascii 300))
    (patient-affected principal)
    (corrective-action (string-ascii 200))
)
    (let (
        (violation-id (var-get next-violation-id))
        (current-time u1000)
    )
        (asserts! (<= severity-level u5) ERR-INVALID-INPUT)
        (asserts! (> (len description) u0) ERR-INVALID-INPUT)
        
        ;; Record the violation
        (map-set protocol-violations violation-id {
            trial-id: trial-id,
            violation-type: violation-type,
            severity-level: severity-level,
            description: description,
            reported-by: tx-sender,
            report-date: current-time,
            patient-affected: patient-affected,
            corrective-action: corrective-action,
            resolved: false,
            resolution-date: u0,
            regulatory-reported: (>= severity-level u3)
        })
        
        ;; Update counters
        (var-set next-violation-id (+ violation-id u1))
        (var-set total-violations (+ (var-get total-violations) u1))
        
        (ok violation-id)
    )
)

;; Verify trial endpoint achievement
(define-public (verify-endpoint
    (trial-id uint)
    (endpoint-type (string-ascii 30))
    (current-value uint)
    (statistical-significance uint)
)
    (let (
        (endpoint-key { trial-id: trial-id, endpoint-type: endpoint-type })
        (endpoint-data (unwrap! (map-get? trial-endpoints endpoint-key) ERR-DATA-NOT-FOUND))
        (current-time u1000)
    )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (<= statistical-significance u10000) ERR-INVALID-INPUT)
        
        ;; Update endpoint status
        (map-set trial-endpoints endpoint-key
            (merge endpoint-data {
                current-value: current-value,
                achievement-status: (>= current-value (get target-value endpoint-data)),
                verified-date: current-time,
                statistical-significance: statistical-significance
            })
        )
        
        (ok (>= current-value (get target-value endpoint-data)))
    )
)

;; Distribute compensation to patients
(define-public (distribute-compensation
    (trial-id uint)
    (patient-id principal)
    (compensation-type (string-ascii 20))
    (amount uint)
)
    (let (
        (compensation-key { trial-id: trial-id, patient-id: patient-id })
        (current-time u1000)
    )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (> amount u0) ERR-INVALID-INPUT)
        
        ;; Transfer compensation
        (try! (as-contract (stx-transfer? amount tx-sender patient-id)))
        
        ;; Update compensation record
        (match (map-get? patient-compensation compensation-key)
            existing-comp (map-set patient-compensation compensation-key
                (merge existing-comp {
                    total-earned: (+ (get total-earned existing-comp) amount),
                    last-payment-date: current-time,
                    payment-status: "paid"
                })
            )
            (map-set patient-compensation compensation-key {
                base-compensation: (if (is-eq compensation-type "base") amount u0),
                milestone-bonuses: (if (is-eq compensation-type "milestone") amount u0),
                completion-bonus: (if (is-eq compensation-type "completion") amount u0),
                total-earned: amount,
                last-payment-date: current-time,
                payment-status: "paid",
                compensation-tier: u1,
                risk-adjustment: u100
            })
        )
        
        ;; Update global counter
        (var-set total-compensation-paid (+ (var-get total-compensation-paid) amount))
        
        (ok true)
    )
)

;; Generate regulatory report
(define-public (generate-regulatory-report
    (report-type (string-ascii 50))
    (trial-id uint)
    (period-start uint)
    (period-end uint)
    (report-hash (buff 32))
)
    (let (
        (report-id (var-get next-data-id))
        (current-time u1000)
    )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (< period-start period-end) ERR-INVALID-INPUT)
        
        ;; Create regulatory report
        (map-set regulatory-reports report-id {
            report-type: report-type,
            trial-id: trial-id,
            reporting-period-start: period-start,
            reporting-period-end: period-end,
            generated-by: tx-sender,
            generation-date: current-time,
            report-hash: report-hash,
            submitted-to-authority: false,
            authority-response: "",
            compliance-rating: u95
        })
        
        (ok report-id)
    )
)

;; Set trial endpoint targets
(define-public (set-trial-endpoint
    (trial-id uint)
    (endpoint-type (string-ascii 30))
    (description (string-ascii 200))
    (target-value uint)
    (deadline uint)
    (priority uint)
)
    (let (
        (endpoint-key { trial-id: trial-id, endpoint-type: endpoint-type })
        (current-time u1000)
    )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (> deadline current-time) ERR-INVALID-INPUT)
        (asserts! (<= priority u5) ERR-INVALID-INPUT)
        
        (map-set trial-endpoints endpoint-key {
            endpoint-description: description,
            target-value: target-value,
            current-value: u0,
            measurement-unit: "",
            achievement-status: false,
            deadline: deadline,
            verified-date: u0,
            statistical-significance: u0,
            endpoint-priority: priority
        })
        
        (ok true)
    )
)

;; Log data access for audit trails
(define-public (log-data-access
    (data-id uint)
    (access-purpose (string-ascii 100))
    (access-duration uint)
)
    (let (
        (log-id (var-get next-data-id))
        (current-time u1000)
        (data-record (unwrap! (map-get? trial-data data-id) ERR-DATA-NOT-FOUND))
    )
        (map-set data-access-log log-id {
            data-id: data-id,
            accessed-by: tx-sender,
            access-date: current-time,
            access-purpose: access-purpose,
            access-duration: access-duration,
            authorized: true,
            patient-consent-verified: true
        })
        
        (ok log-id)
    )
)

;; Read-only functions

;; Get trial data record
(define-read-only (get-trial-data (data-id uint))
    (map-get? trial-data data-id)
)

;; Get protocol violation details
(define-read-only (get-protocol-violation (violation-id uint))
    (map-get? protocol-violations violation-id)
)

;; Get trial endpoint status
(define-read-only (get-trial-endpoint (trial-id uint) (endpoint-type (string-ascii 30)))
    (map-get? trial-endpoints { trial-id: trial-id, endpoint-type: endpoint-type })
)

;; Get patient compensation details
(define-read-only (get-patient-compensation (trial-id uint) (patient-id principal))
    (map-get? patient-compensation { trial-id: trial-id, patient-id: patient-id })
)

;; Get regulatory report
(define-read-only (get-regulatory-report (report-id uint))
    (map-get? regulatory-reports report-id)
)

;; Get data access log
(define-read-only (get-data-access-log (log-id uint))
    (map-get? data-access-log log-id)
)

;; Get total compensation paid
(define-read-only (get-total-compensation-paid)
    (var-get total-compensation-paid)
)

;; Get total violations count
(define-read-only (get-total-violations)
    (var-get total-violations)
)

;; Check if endpoint is achieved
(define-read-only (is-endpoint-achieved (trial-id uint) (endpoint-type (string-ascii 30)))
    (match (map-get? trial-endpoints { trial-id: trial-id, endpoint-type: endpoint-type })
        endpoint-data (get achievement-status endpoint-data)
        false
    )
)

;; Verify data integrity
(define-read-only (verify-data-integrity (data-id uint))
    (match (map-get? trial-data data-id)
        data-record (and
            (get regulatory-compliant data-record)
            (>= (get data-quality-score data-record) u70)
        )
        false
    )
)

;; title: trial-data-integrity
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

