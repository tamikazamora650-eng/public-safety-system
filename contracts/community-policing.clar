;; Community Policing Contract
;; A comprehensive system for building trust between law enforcement and communities
;; Enables community feedback, officer accountability, and transparency initiatives

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-invalid-rating (err u203))
(define-constant err-already-rated (err u204))
(define-constant err-invalid-status (err u205))

;; Rating scales (1-5)
(define-constant min-rating u1)
(define-constant max-rating u5)

;; Officer status types
(define-constant officer-active u1)
(define-constant officer-inactive u2)
(define-constant officer-suspended u3)

;; Interaction types
(define-constant interaction-traffic-stop u1)
(define-constant interaction-emergency-response u2)
(define-constant interaction-community-event u3)
(define-constant interaction-patrol u4)
(define-constant interaction-investigation u5)

;; Data Variables
(define-data-var next-officer-id uint u1)
(define-data-var next-feedback-id uint u1)
(define-data-var next-interaction-id uint u1)
(define-data-var total-feedback-entries uint u0)
(define-data-var community-trust-score uint u0)

;; Data Maps

;; Officer profiles and performance tracking
(define-map officers
    { officer-id: uint }
    {
        officer-name: (string-ascii 50),
        badge-number: (string-ascii 20),
        department: (string-ascii 50),
        rank: (string-ascii 30),
        years-service: uint,
        status: uint,
        total-interactions: uint,
        average-rating: uint,
        commendations: uint,
        complaints: uint,
        last-updated: uint
    }
)

;; Community feedback and ratings
(define-map feedback-entries
    { feedback-id: uint }
    {
        submitter: principal,
        officer-id: uint,
        interaction-type: uint,
        rating: uint,
        comments: (string-ascii 500),
        incident-location: (string-ascii 100),
        timestamp: uint,
        verified: bool,
        anonymous: bool
    }
)

;; Police-citizen interactions tracking
(define-map interactions
    { interaction-id: uint }
    {
        officer-id: uint,
        interaction-type: uint,
        location: (string-ascii 100),
        description: (string-ascii 300),
        timestamp: uint,
        duration: uint,
        outcome: (string-ascii 200),
        feedback-received: bool
    }
)

;; Community engagement metrics
(define-map engagement-metrics
    { metric-type: (string-ascii 30) }
    {
        value: uint,
        last-updated: uint,
        trend: (string-ascii 20)
    }
)

;; Authorized administrators (department supervisors)
(define-map authorized-admins
    { admin: principal }
    { authorized: bool, department: (string-ascii 50) }
)

;; Trust-building initiatives tracking
(define-map trust-initiatives
    { initiative-id: uint }
    {
        title: (string-ascii 100),
        description: (string-ascii 300),
        organizer: principal,
        start-date: uint,
        end-date: uint,
        participants: uint,
        success-rating: uint,
        status: (string-ascii 20)
    }
)

;; Private Functions

;; Check if caller is authorized admin
(define-private (is-authorized-admin (caller principal))
    (default-to false (get authorized (map-get? authorized-admins { admin: caller })))
)

;; Validate rating range
(define-private (is-valid-rating (rating uint))
    (and (>= rating min-rating) (<= rating max-rating))
)

;; Validate officer status
(define-private (is-valid-officer-status (status uint))
    (and (>= status officer-active) (<= status officer-suspended))
)

;; Calculate average rating
(define-private (calculate-average (current-avg uint) (current-count uint) (new-rating uint))
    (if (is-eq current-count u0)
        new-rating
        (/ (+ (* current-avg current-count) new-rating) (+ current-count u1))
    )
)

;; Update community trust score
(define-private (update-trust-score (rating uint))
    (let
        (
            (current-score (var-get community-trust-score))
            (total-feedback (var-get total-feedback-entries))
        )
        (if (> total-feedback u0)
            (var-set community-trust-score (/ (+ (* current-score total-feedback) (* rating u20)) (+ total-feedback u1)))
            (var-set community-trust-score (* rating u20))
        )
    )
)

;; Public Functions

;; Initialize contract (only owner)
(define-public (initialize)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set authorized-admins { admin: contract-owner } { authorized: true, department: "Administration" })
        (var-set community-trust-score u80) ;; Start with neutral trust score
        (ok true)
    )
)

;; Add authorized admin (only owner)
(define-public (add-admin (admin principal) (department (string-ascii 50)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set authorized-admins { admin: admin } { authorized: true, department: department }))
    )
)

;; Register police officer (admin only)
(define-public (register-officer
    (officer-name (string-ascii 50))
    (badge-number (string-ascii 20))
    (department (string-ascii 50))
    (rank (string-ascii 30))
    (years-service uint)
)
    (begin
        (asserts! (is-authorized-admin tx-sender) err-unauthorized)
        
        (let
            (
                (officer-id (var-get next-officer-id))
                (current-time stacks-block-height)
            )
            (map-set officers
                { officer-id: officer-id }
                {
                    officer-name: officer-name,
                    badge-number: badge-number,
                    department: department,
                    rank: rank,
                    years-service: years-service,
                    status: officer-active,
                    total-interactions: u0,
                    average-rating: u0,
                    commendations: u0,
                    complaints: u0,
                    last-updated: current-time
                }
            )
            
            (var-set next-officer-id (+ officer-id u1))
            (ok officer-id)
        )
    )
)

;; Submit community feedback
(define-public (submit-feedback
    (officer-id uint)
    (interaction-type uint)
    (rating uint)
    (comments (string-ascii 500))
    (incident-location (string-ascii 100))
    (anonymous bool)
)
    (let
        (
            (feedback-id (var-get next-feedback-id))
            (current-time stacks-block-height)
            (officer (unwrap! (map-get? officers { officer-id: officer-id }) err-not-found))
        )
        (asserts! (is-valid-rating rating) err-invalid-rating)
        
        ;; Create feedback entry
        (map-set feedback-entries
            { feedback-id: feedback-id }
            {
                submitter: tx-sender,
                officer-id: officer-id,
                interaction-type: interaction-type,
                rating: rating,
                comments: comments,
                incident-location: incident-location,
                timestamp: current-time,
                verified: false,
                anonymous: anonymous
            }
        )
        
        ;; Update officer statistics
        (let
            (
                (new-average (calculate-average (get average-rating officer) (get total-interactions officer) rating))
                (updated-interactions (+ (get total-interactions officer) u1))
            )
            (map-set officers
                { officer-id: officer-id }
                (merge officer {
                    total-interactions: updated-interactions,
                    average-rating: new-average,
                    last-updated: current-time,
                    complaints: (if (< rating u3) (+ (get complaints officer) u1) (get complaints officer)),
                    commendations: (if (> rating u4) (+ (get commendations officer) u1) (get commendations officer))
                })
            )
        )
        
        ;; Update community trust score
        (update-trust-score rating)
        
        (var-set next-feedback-id (+ feedback-id u1))
        (var-set total-feedback-entries (+ (var-get total-feedback-entries) u1))
        
        (ok feedback-id)
    )
)

;; Record police interaction (admin/officer only)
(define-public (record-interaction
    (officer-id uint)
    (interaction-type uint)
    (location (string-ascii 100))
    (description (string-ascii 300))
    (duration uint)
    (outcome (string-ascii 200))
)
    (begin
        (asserts! (is-authorized-admin tx-sender) err-unauthorized)
        
        (let
            (
                (interaction-id (var-get next-interaction-id))
                (current-time stacks-block-height)
            )
            (map-set interactions
                { interaction-id: interaction-id }
                {
                    officer-id: officer-id,
                    interaction-type: interaction-type,
                    location: location,
                    description: description,
                    timestamp: current-time,
                    duration: duration,
                    outcome: outcome,
                    feedback-received: false
                }
            )
            
            (var-set next-interaction-id (+ interaction-id u1))
            (ok interaction-id)
        )
    )
)

;; Update officer status (admin only)
(define-public (update-officer-status (officer-id uint) (new-status uint))
    (begin
        (asserts! (is-authorized-admin tx-sender) err-unauthorized)
        (asserts! (is-valid-officer-status new-status) err-invalid-status)
        
        (let
            (
                (officer (unwrap! (map-get? officers { officer-id: officer-id }) err-not-found))
                (current-time stacks-block-height)
            )
            (map-set officers
                { officer-id: officer-id }
                (merge officer { status: new-status, last-updated: current-time })
            )
            
            (ok true)
        )
    )
)

;; Verify feedback entry (admin only)
(define-public (verify-feedback (feedback-id uint))
    (begin
        (asserts! (is-authorized-admin tx-sender) err-unauthorized)
        
        (let
            (
                (feedback (unwrap! (map-get? feedback-entries { feedback-id: feedback-id }) err-not-found))
            )
            (map-set feedback-entries
                { feedback-id: feedback-id }
                (merge feedback { verified: true })
            )
            
            (ok true)
        )
    )
)

;; Read-only functions

;; Get officer details
(define-read-only (get-officer (officer-id uint))
    (map-get? officers { officer-id: officer-id })
)

;; Get feedback entry
(define-read-only (get-feedback (feedback-id uint))
    (map-get? feedback-entries { feedback-id: feedback-id })
)

;; Get interaction details
(define-read-only (get-interaction (interaction-id uint))
    (map-get? interactions { interaction-id: interaction-id })
)

;; Get community trust metrics
(define-read-only (get-community-metrics)
    {
        total-feedback: (var-get total-feedback-entries),
        community-trust-score: (var-get community-trust-score),
        next-officer-id: (var-get next-officer-id),
        next-feedback-id: (var-get next-feedback-id),
        next-interaction-id: (var-get next-interaction-id)
    }
)

;; Get engagement metric
(define-read-only (get-engagement-metric (metric-type (string-ascii 30)))
    (map-get? engagement-metrics { metric-type: metric-type })
)

;; Check admin authorization
(define-read-only (check-admin-auth (admin principal))
    (is-authorized-admin admin)
)

;; Get trust initiative
(define-read-only (get-trust-initiative (initiative-id uint))
    (map-get? trust-initiatives { initiative-id: initiative-id })
)

