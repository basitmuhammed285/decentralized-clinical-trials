;; Patient Consent Manager Contract
;; Manages informed consent processes, tracks consent modifications,
;; ensures patient privacy rights, and maintains regulatory compliance

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-INPUT (err u101))
(define-constant ERR-CONSENT-NOT-FOUND (err u102))
(define-constant ERR-CONSENT-ALREADY-EXISTS (err u103))
(define-constant ERR-CONSENT-EXPIRED (err u104))
(define-constant ERR-TRIAL-NOT-FOUND (err u105))
(define-constant ERR-INVALID-PERMISSIONS (err u106))
(define-constant ERR-WITHDRAWAL-NOT-ALLOWED (err u107))
(define-constant ERR-COMPLIANCE-VIOLATION (err u108))
(define-constant CONSENT-VALIDITY-PERIOD u525600) ;; ~1 year in blocks

;; Data Variables
(define-data-var next-consent-id uint u1)
(define-data-var next-trial-id uint u1)
(define-data-var total-consents uint u0)
(define-data-var total-withdrawals uint u0)

;; Data Maps
(define-map consent-records uint {
    patient-id: principal,
    trial-id: uint,
    consent-type: (string-ascii 50),
    consent-status: (string-ascii 20),
    consent-date: uint,
    expiry-date: uint,
    withdrawal-date: uint,
    consent-version: uint,
    regulatory-approval: bool,
    data-usage-permissions: uint,
    privacy-level: uint,
    emergency-contact: principal,
    witness-signature: principal
})

(define-map trial-protocols uint {
    trial-name: (string-ascii 100),
    principal-investigator: principal,
    protocol-version: uint,
    regulatory-body: (string-ascii 50),
    approval-number: (string-ascii 50),
    start-date: uint,
    end-date: uint,
    max-participants: uint,
    current-participants: uint,
    consent-requirements: uint,
    risk-level: uint,
    compensation-model: uint
})

(define-map patient-profiles principal {
    patient-name: (string-ascii 100),
    date-of-birth: uint,
    medical-record-number: (string-ascii 50),
    emergency-contact: principal,
    consent-history: uint,
    active-trials: uint,
    total-participation: uint,
    last-consent-date: uint,
    compliance-score: uint,
    privacy-preferences: uint
})

(define-map data-access-permissions { consent-id: uint, data-type: (string-ascii 30) } {
    access-granted: bool,
    access-level: uint,
    purpose: (string-ascii 100),
    retention-period: uint,
    sharing-allowed: bool,
    anonymization-required: bool,
    granted-date: uint,
    revoked-date: uint
})

(define-map consent-modifications uint {
    original-consent-id: uint,
    modification-type: (string-ascii 30),
    modification-reason: (string-ascii 200),
    modified-by: principal,
    modification-date: uint,
    approval-required: bool,
    approved-by: principal,
    approval-date: uint,
    regulatory-notification: bool
})

(define-map regulatory-compliance { trial-id: uint, compliance-type: (string-ascii 30) } {
    regulation-name: (string-ascii 50),
    compliance-status: bool,
    last-audit-date: uint,
    next-audit-date: uint,
    violations-count: uint,
    corrective-actions: (string-ascii 200),
    regulatory-contact: principal,
    certification-hash: (buff 32)
})

;; Public Functions

;; Register a new clinical trial
(define-public (register-trial
    (trial-name (string-ascii 100))
    (protocol-version uint)
    (regulatory-body (string-ascii 50))
    (approval-number (string-ascii 50))
    (end-date uint)
    (max-participants uint)
    (risk-level uint)
)
    (let (
        (trial-id (var-get next-trial-id))
        (current-time u1000)
    )
        (asserts! (> end-date current-time) ERR-INVALID-INPUT)
        (asserts! (> max-participants u0) ERR-INVALID-INPUT)
        (asserts! (<= risk-level u5) ERR-INVALID-INPUT)
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        
        ;; Store trial protocol
        (map-set trial-protocols trial-id {
            trial-name: trial-name,
            principal-investigator: tx-sender,
            protocol-version: protocol-version,
            regulatory-body: regulatory-body,
            approval-number: approval-number,
            start-date: current-time,
            end-date: end-date,
            max-participants: max-participants,
            current-participants: u0,
            consent-requirements: u1,
            risk-level: risk-level,
            compensation-model: u1
        })
        
        ;; Update counters
        (var-set next-trial-id (+ trial-id u1))
        
        (ok trial-id)
    )
)

;; Create informed consent for a patient
(define-public (create-consent-form
    (patient-id principal)
    (trial-id uint)
    (consent-type (string-ascii 50))
    (data-usage-permissions uint)
    (privacy-level uint)
    (emergency-contact principal)
    (witness-signature principal)
)
    (let (
        (consent-id (var-get next-consent-id))
        (current-time u1000)
        (trial-data (unwrap! (map-get? trial-protocols trial-id) ERR-TRIAL-NOT-FOUND))
    )
        ;; Validation checks
        (asserts! (< (get current-participants trial-data) (get max-participants trial-data)) ERR-INVALID-INPUT)
        (asserts! (< current-time (get end-date trial-data)) ERR-INVALID-INPUT)
        (asserts! (<= privacy-level u3) ERR-INVALID-INPUT)
        (asserts! (is-none (map-get? consent-records consent-id)) ERR-CONSENT-ALREADY-EXISTS)
        
        ;; Create consent record
        (map-set consent-records consent-id {
            patient-id: patient-id,
            trial-id: trial-id,
            consent-type: consent-type,
            consent-status: "active",
            consent-date: current-time,
            expiry-date: (+ current-time CONSENT-VALIDITY-PERIOD),
            withdrawal-date: u0,
            consent-version: u1,
            regulatory-approval: true,
            data-usage-permissions: data-usage-permissions,
            privacy-level: privacy-level,
            emergency-contact: emergency-contact,
            witness-signature: witness-signature
        })
        
        ;; Update trial participant count
        (map-set trial-protocols trial-id
            (merge trial-data {
                current-participants: (+ (get current-participants trial-data) u1)
            })
        )
        
        ;; Update patient profile
        (match (map-get? patient-profiles patient-id)
            existing-profile (map-set patient-profiles patient-id
                (merge existing-profile {
                    consent-history: (+ (get consent-history existing-profile) u1),
                    active-trials: (+ (get active-trials existing-profile) u1),
                    last-consent-date: current-time
                })
            )
            (map-set patient-profiles patient-id {
                patient-name: "",
                date-of-birth: u0,
                medical-record-number: "",
                emergency-contact: emergency-contact,
                consent-history: u1,
                active-trials: u1,
                total-participation: u1,
                last-consent-date: current-time,
                compliance-score: u100,
                privacy-preferences: privacy-level
            })
        )
        
        ;; Update global counters
        (var-set next-consent-id (+ consent-id u1))
        (var-set total-consents (+ (var-get total-consents) u1))
        
        (ok consent-id)
    )
)

;; Update patient consent permissions
(define-public (update-consent-permissions
    (consent-id uint)
    (new-data-permissions uint)
    (new-privacy-level uint)
    (modification-reason (string-ascii 200))
)
    (let (
        (consent-data (unwrap! (map-get? consent-records consent-id) ERR-CONSENT-NOT-FOUND))
        (current-time u1000)
        (modification-id (var-get next-consent-id))
    )
        ;; Verify consent is active and patient is authorized
        (asserts! (is-eq tx-sender (get patient-id consent-data)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get consent-status consent-data) "active") ERR-CONSENT-EXPIRED)
        (asserts! (< current-time (get expiry-date consent-data)) ERR-CONSENT-EXPIRED)
        (asserts! (<= new-privacy-level u3) ERR-INVALID-INPUT)
        
        ;; Record the modification
        (map-set consent-modifications modification-id {
            original-consent-id: consent-id,
            modification-type: "permission-update",
            modification-reason: modification-reason,
            modified-by: tx-sender,
            modification-date: current-time,
            approval-required: false,
            approved-by: tx-sender,
            approval-date: current-time,
            regulatory-notification: false
        })
        
        ;; Update consent record
        (map-set consent-records consent-id
            (merge consent-data {
                data-usage-permissions: new-data-permissions,
                privacy-level: new-privacy-level,
                consent-version: (+ (get consent-version consent-data) u1)
            })
        )
        
        (ok true)
    )
)

;; Grant specific data access permissions
(define-public (grant-data-access
    (consent-id uint)
    (data-type (string-ascii 30))
    (access-level uint)
    (purpose (string-ascii 100))
    (retention-period uint)
    (sharing-allowed bool)
)
    (let (
        (consent-data (unwrap! (map-get? consent-records consent-id) ERR-CONSENT-NOT-FOUND))
        (current-time u1000)
        (access-key { consent-id: consent-id, data-type: data-type })
    )
        ;; Authorization check
        (asserts! (is-eq tx-sender (get patient-id consent-data)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get consent-status consent-data) "active") ERR-CONSENT-EXPIRED)
        (asserts! (<= access-level u3) ERR-INVALID-INPUT)
        
        ;; Grant data access
        (map-set data-access-permissions access-key {
            access-granted: true,
            access-level: access-level,
            purpose: purpose,
            retention-period: retention-period,
            sharing-allowed: sharing-allowed,
            anonymization-required: (if (>= (get privacy-level consent-data) u2) true false),
            granted-date: current-time,
            revoked-date: u0
        })
        
        (ok true)
    )
)

;; Revoke data access permissions
(define-public (revoke-data-access
    (consent-id uint)
    (data-type (string-ascii 30))
)
    (let (
        (consent-data (unwrap! (map-get? consent-records consent-id) ERR-CONSENT-NOT-FOUND))
        (current-time u1000)
        (access-key { consent-id: consent-id, data-type: data-type })
        (access-data (unwrap! (map-get? data-access-permissions access-key) ERR-INVALID-PERMISSIONS))
    )
        ;; Authorization check
        (asserts! (is-eq tx-sender (get patient-id consent-data)) ERR-NOT-AUTHORIZED)
        (asserts! (get access-granted access-data) ERR-INVALID-PERMISSIONS)
        
        ;; Revoke access
        (map-set data-access-permissions access-key
            (merge access-data {
                access-granted: false,
                revoked-date: current-time
            })
        )
        
        (ok true)
    )
)

;; Withdraw from clinical trial
(define-public (withdraw-consent (consent-id uint) (withdrawal-reason (string-ascii 200)))
    (let (
        (consent-data (unwrap! (map-get? consent-records consent-id) ERR-CONSENT-NOT-FOUND))
        (current-time u1000)
        (trial-data (unwrap! (map-get? trial-protocols (get trial-id consent-data)) ERR-TRIAL-NOT-FOUND))
    )
        ;; Authorization and validity checks
        (asserts! (is-eq tx-sender (get patient-id consent-data)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get consent-status consent-data) "active") ERR-WITHDRAWAL-NOT-ALLOWED)
        
        ;; Update consent status
        (map-set consent-records consent-id
            (merge consent-data {
                consent-status: "withdrawn",
                withdrawal-date: current-time
            })
        )
        
        ;; Update trial participant count
        (map-set trial-protocols (get trial-id consent-data)
            (merge trial-data {
                current-participants: (- (get current-participants trial-data) u1)
            })
        )
        
        ;; Update patient profile
        (match (map-get? patient-profiles (get patient-id consent-data))
            existing-profile (map-set patient-profiles (get patient-id consent-data)
                (merge existing-profile {
                    active-trials: (- (get active-trials existing-profile) u1)
                })
            )
            false
        )
        
        ;; Update global counters
        (var-set total-withdrawals (+ (var-get total-withdrawals) u1))
        
        (ok true)
    )
)

;; Update patient profile information
(define-public (update-patient-profile
    (patient-name (string-ascii 100))
    (medical-record-number (string-ascii 50))
    (privacy-preferences uint)
)
    (let (
        (current-time u1000)
    )
        (asserts! (<= privacy-preferences u3) ERR-INVALID-INPUT)
        
        (match (map-get? patient-profiles tx-sender)
            existing-profile (map-set patient-profiles tx-sender
                (merge existing-profile {
                    patient-name: patient-name,
                    medical-record-number: medical-record-number,
                    privacy-preferences: privacy-preferences
                })
            )
            (map-set patient-profiles tx-sender {
                patient-name: patient-name,
                date-of-birth: u0,
                medical-record-number: medical-record-number,
                emergency-contact: tx-sender,
                consent-history: u0,
                active-trials: u0,
                total-participation: u0,
                last-consent-date: u0,
                compliance-score: u100,
                privacy-preferences: privacy-preferences
            })
        )
        
        (ok true)
    )
)

;; Verify regulatory compliance
(define-public (verify-compliance
    (trial-id uint)
    (compliance-type (string-ascii 30))
    (regulation-name (string-ascii 50))
    (certification-hash (buff 32))
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        
        (let (
            (current-time u1000)
            (compliance-key { trial-id: trial-id, compliance-type: compliance-type })
        )
            (map-set regulatory-compliance compliance-key {
                regulation-name: regulation-name,
                compliance-status: true,
                last-audit-date: current-time,
                next-audit-date: (+ current-time u52560), ;; ~90 days
                violations-count: u0,
                corrective-actions: "",
                regulatory-contact: tx-sender,
                certification-hash: certification-hash
            })
        )
        
        (ok true)
    )
)

;; Read-only functions

;; Get consent record details
(define-read-only (get-consent-record (consent-id uint))
    (map-get? consent-records consent-id)
)

;; Get trial protocol information
(define-read-only (get-trial-protocol (trial-id uint))
    (map-get? trial-protocols trial-id)
)

;; Get patient profile
(define-read-only (get-patient-profile (patient principal))
    (map-get? patient-profiles patient)
)

;; Get data access permissions
(define-read-only (get-data-access (consent-id uint) (data-type (string-ascii 30)))
    (map-get? data-access-permissions { consent-id: consent-id, data-type: data-type })
)

;; Get consent modification history
(define-read-only (get-consent-modifications (modification-id uint))
    (map-get? consent-modifications modification-id)
)

;; Get regulatory compliance status
(define-read-only (get-compliance-status (trial-id uint) (compliance-type (string-ascii 30)))
    (map-get? regulatory-compliance { trial-id: trial-id, compliance-type: compliance-type })
)

;; Get total consents count
(define-read-only (get-total-consents)
    (var-get total-consents)
)

;; Get total withdrawals count
(define-read-only (get-total-withdrawals)
    (var-get total-withdrawals)
)

;; Check if consent is valid and active
(define-read-only (is-consent-valid (consent-id uint))
    (match (map-get? consent-records consent-id)
        consent-data (and
            (is-eq (get consent-status consent-data) "active")
            (< u1000 (get expiry-date consent-data))
            (get regulatory-approval consent-data)
        )
        false
    )
)

;; Check if patient has access to specific data type
(define-read-only (has-data-access (consent-id uint) (data-type (string-ascii 30)))
    (match (map-get? data-access-permissions { consent-id: consent-id, data-type: data-type })
        access-data (and
            (get access-granted access-data)
            (is-eq (get revoked-date access-data) u0)
        )
        false
    )
)

;; title: patient-consent-manager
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

