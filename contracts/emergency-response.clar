;; Emergency Response Contract
;; A comprehensive system for managing emergency incidents, resources, and response coordination
;; Provides transparency and efficient coordination for public safety operations

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-priority (err u105))

;; Emergency incident statuses
(define-constant status-reported u1)
(define-constant status-dispatched u2)
(define-constant status-in-progress u3)
(define-constant status-resolved u4)
(define-constant status-closed u5)

;; Priority levels
(define-constant priority-critical u1)
(define-constant priority-high u2)
(define-constant priority-medium u3)
(define-constant priority-low u4)

;; Data Variables
(define-data-var next-incident-id uint u1)
(define-data-var next-resource-id uint u1)
(define-data-var total-incidents uint u0)
(define-data-var active-incidents uint u0)

;; Data Maps

;; Emergency incidents tracking
(define-map incidents
    { incident-id: uint }
    {
        reporter: principal,
        incident-type: (string-ascii 50),
        location: (string-ascii 100),
        description: (string-ascii 500),
        priority: uint,
        status: uint,
        timestamp: uint,
        assigned-resources: (list 10 uint),
        resolution-notes: (string-ascii 500),
        response-time: uint
    }
)

;; Emergency resources (ambulances, fire trucks, police units, etc.)
(define-map resources
    { resource-id: uint }
    {
        resource-type: (string-ascii 30),
        unit-identifier: (string-ascii 20),
        status: (string-ascii 20),
        current-location: (string-ascii 100),
        assigned-incident: (optional uint),
        capacity: uint,
        last-updated: uint
    }
)

;; Authorized dispatchers
(define-map authorized-dispatchers
    { dispatcher: principal }
    { authorized: bool }
)

;; Response team assignments
(define-map incident-assignments
    { incident-id: uint, resource-id: uint }
    { assigned-at: uint, assigned-by: principal }
)

;; Incident statistics by type
(define-map incident-stats
    { incident-type: (string-ascii 50) }
    { count: uint, avg-response-time: uint }
)

;; Private Functions

;; Check if caller is authorized dispatcher
(define-private (is-authorized-dispatcher (caller principal))
    (default-to false (get authorized (map-get? authorized-dispatchers { dispatcher: caller })))
)

;; Validate priority level
(define-private (is-valid-priority (priority uint))
    (and (>= priority priority-critical) (<= priority priority-low))
)

;; Validate status
(define-private (is-valid-status (status uint))
    (and (>= status status-reported) (<= status status-closed))
)

;; Calculate response time
(define-private (calculate-response-time (start-time uint) (end-time uint))
    (if (> end-time start-time)
        (- end-time start-time)
        u0
    )
)

;; Public Functions

;; Initialize contract (only owner)
(define-public (initialize)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set authorized-dispatchers { dispatcher: contract-owner } { authorized: true })
        (ok true)
    )
)

;; Add authorized dispatcher (only owner)
(define-public (add-dispatcher (dispatcher principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set authorized-dispatchers { dispatcher: dispatcher } { authorized: true }))
    )
)

;; Report emergency incident
(define-public (report-incident 
    (incident-type (string-ascii 50))
    (location (string-ascii 100))
    (description (string-ascii 500))
    (priority uint)
)
    (let
        (
            (incident-id (var-get next-incident-id))
            (current-time stacks-block-height)
        )
        (asserts! (is-valid-priority priority) err-invalid-priority)
        
        (map-set incidents
            { incident-id: incident-id }
            {
                reporter: tx-sender,
                incident-type: incident-type,
                location: location,
                description: description,
                priority: priority,
                status: status-reported,
                timestamp: current-time,
                assigned-resources: (list),
                resolution-notes: "",
                response-time: u0
            }
        )
        
        (var-set next-incident-id (+ incident-id u1))
        (var-set total-incidents (+ (var-get total-incidents) u1))
        (var-set active-incidents (+ (var-get active-incidents) u1))
        
        ;; Update incident statistics
        (let
            (
                (current-stats (default-to { count: u0, avg-response-time: u0 }
                    (map-get? incident-stats { incident-type: incident-type })))
            )
            (map-set incident-stats
                { incident-type: incident-type }
                { count: (+ (get count current-stats) u1), avg-response-time: (get avg-response-time current-stats) }
            )
        )
        
        (ok incident-id)
    )
)

;; Register emergency resource
(define-public (register-resource
    (resource-type (string-ascii 30))
    (unit-identifier (string-ascii 20))
    (current-location (string-ascii 100))
    (capacity uint)
)
    (begin
        (asserts! (is-authorized-dispatcher tx-sender) err-unauthorized)
        
        (let
            (
                (resource-id (var-get next-resource-id))
                (current-time stacks-block-height)
            )
            (map-set resources
                { resource-id: resource-id }
                {
                    resource-type: resource-type,
                    unit-identifier: unit-identifier,
                    status: "available",
                    current-location: current-location,
                    assigned-incident: none,
                    capacity: capacity,
                    last-updated: current-time
                }
            )
            
            (var-set next-resource-id (+ resource-id u1))
            (ok resource-id)
        )
    )
)

;; Assign resource to incident
(define-public (assign-resource (incident-id uint) (resource-id uint))
    (begin
        (asserts! (is-authorized-dispatcher tx-sender) err-unauthorized)
        
        (let
            (
                (incident (unwrap! (map-get? incidents { incident-id: incident-id }) err-not-found))
                (resource (unwrap! (map-get? resources { resource-id: resource-id }) err-not-found))
                (current-time stacks-block-height)
            )
            ;; Update incident with assigned resource
            (let
                (
                    (updated-resources (unwrap-panic (as-max-len? (append (get assigned-resources incident) resource-id) u10)))
                )
                (map-set incidents
                    { incident-id: incident-id }
                    (merge incident { assigned-resources: updated-resources, status: status-dispatched })
                )
            )
            
            ;; Update resource assignment
            (map-set resources
                { resource-id: resource-id }
                (merge resource { assigned-incident: (some incident-id), status: "assigned" })
            )
            
            ;; Record assignment
            (map-set incident-assignments
                { incident-id: incident-id, resource-id: resource-id }
                { assigned-at: current-time, assigned-by: tx-sender }
            )
            
            (ok true)
        )
    )
)

;; Update incident status
(define-public (update-incident-status 
    (incident-id uint) 
    (new-status uint)
    (resolution-notes (string-ascii 500))
)
    (begin
        (asserts! (is-authorized-dispatcher tx-sender) err-unauthorized)
        (asserts! (is-valid-status new-status) err-invalid-status)
        
        (let
            (
                (incident (unwrap! (map-get? incidents { incident-id: incident-id }) err-not-found))
                (current-time stacks-block-height)
            )
            (let
                (
                    (response-time (if (is-eq new-status status-resolved)
                        (calculate-response-time (get timestamp incident) current-time)
                        (get response-time incident)
                    ))
                )
                (map-set incidents
                    { incident-id: incident-id }
                    (merge incident {
                        status: new-status,
                        resolution-notes: resolution-notes,
                        response-time: response-time
                    })
                )
                
                ;; If incident is closed, update active count
                (if (is-eq new-status status-closed)
                    (var-set active-incidents (- (var-get active-incidents) u1))
                    true
                )
                
                (ok true)
            )
        )
    )
)

;; Read-only functions

;; Get incident details
(define-read-only (get-incident (incident-id uint))
    (map-get? incidents { incident-id: incident-id })
)

;; Get resource details  
(define-read-only (get-resource (resource-id uint))
    (map-get? resources { resource-id: resource-id })
)

;; Get system statistics
(define-read-only (get-system-stats)
    {
        total-incidents: (var-get total-incidents),
        active-incidents: (var-get active-incidents),
        next-incident-id: (var-get next-incident-id),
        next-resource-id: (var-get next-resource-id)
    }
)

;; Get incident statistics by type
(define-read-only (get-incident-type-stats (incident-type (string-ascii 50)))
    (map-get? incident-stats { incident-type: incident-type })
)

;; Check if dispatcher is authorized
(define-read-only (check-dispatcher-auth (dispatcher principal))
    (is-authorized-dispatcher dispatcher)
)

