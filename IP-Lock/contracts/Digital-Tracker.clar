;; Digital Asset Ownership Registry Smart Contract
;; A decentralized system for establishing verifiable proof of creation and ownership
;; of intellectual property through cryptographic hashing and blockchain timestamping.
;; Supports registration, ownership transfers, licensing, and metadata management.

;; Authorization and validation error codes
(define-constant ERR-UNAUTHORIZED-ACCESS (err u1000))
(define-constant ERR-INVALID-HASH-LENGTH (err u1001))
(define-constant ERR-EMPTY-HASH-VALUE (err u1002))
(define-constant ERR-DUPLICATE-HASH-ENTRY (err u1003))
(define-constant ERR-RECORD-NOT-FOUND (err u1004))
(define-constant ERR-INVALID-ASSET-ID (err u1005))
(define-constant ERR-ASSET-ID-OUT-OF-RANGE (err u1006))
(define-constant ERR-NOT-ADMIN (err u1007))
(define-constant ERR-REVOKED-REGISTRATION (err u1008))
(define-constant ERR-ARRAY-SIZE-MISMATCH (err u1009))
(define-constant ERR-BATCH-SIZE-EXCEEDED (err u1010))
(define-constant ERR-REGISTRATION-FAILED (err u1011))
(define-constant ERR-INVALID-ADDRESS (err u1012))
(define-constant ERR-INVALID-FEE-AMOUNT (err u1013))
(define-constant ERR-EMPTY-METADATA (err u1014))
(define-constant ERR-FEE-LIMIT-EXCEEDED (err u1015))
(define-constant ERR-LICENSE-NOT-FOUND (err u1016))
(define-constant ERR-LICENSE-EXPIRED (err u1017))
(define-constant ERR-LICENSE-ALREADY-EXISTS (err u1018))

;; System configuration constants
(define-constant maximum-registration-fee u1000000000)
(define-constant zero-address 'SP000000000000000000002Q6VF78)
(define-constant empty-hash 0x0000000000000000000000000000000000000000000000000000000000000000)
(define-constant required-hash-length u32)

;; Administrative control variable
(define-data-var administrator-address principal tx-sender)

;; Asset tracking variables
(define-data-var asset-counter uint u0)
(define-data-var license-counter uint u0)

;; Fee management variable
(define-data-var asset-registration-cost uint u1000000)

;; Primary storage for digital asset records
(define-map digital-assets
  { asset-identifier: uint }
  { 
    original-creator: principal,
    current-owner: principal, 
    registration-height: uint,
    cryptographic-hash: (buff 32),
    metadata-location: (string-utf8 256),
    active-status: bool
  }
)

;; Hash-to-asset lookup index
(define-map content-hash-index
  { cryptographic-hash: (buff 32) }
  { asset-identifier: uint }
)

;; License permission records
(define-map usage-licenses
  { asset-identifier: uint, license-holder: principal }
  {
    permission-type: (string-utf8 64),
    grant-height: uint,
    expiration-height: (optional uint),
    license-terms: (string-utf8 256),
    revocation-status: bool
  }
)

;; Validates caller has administrative privileges
(define-private (caller-is-administrator)
  (is-eq tx-sender (var-get administrator-address))
)

;; Checks if principal address is valid and non-zero
(define-private (valid-principal-address (address principal))
  (not (is-eq address zero-address))
)

;; Verifies metadata string is not empty
(define-private (metadata-provided (metadata-string (string-utf8 256)))
  (> (len metadata-string) u0))

;; Confirms asset identifier is within valid range
(define-private (asset-identifier-valid (identifier uint))
  (and 
    (> identifier u0)
    (<= identifier (var-get asset-counter))
  )
)

;; Determines if license is currently enforceable
(define-private (license-currently-valid (license-record {permission-type: (string-utf8 64), grant-height: uint, expiration-height: (optional uint), license-terms: (string-utf8 256), revocation-status: bool}))
  (and
    (not (get revocation-status license-record))
    (match (get expiration-height license-record)
      expiry-block (>= expiry-block block-height)
      true
    )
  )
)

;; Validates license type is properly specified
(define-private (license-type-valid (permission-type (string-utf8 64)))
  (> (len permission-type) u0)
)

;; Checks expiration is set to future block if provided
(define-private (expiration-date-valid (expiration-block (optional uint)))
  (match expiration-block
    block-number (> block-number block-height)
    true
  )
)

;; Emits registration event to blockchain log
(define-public (emit-registration-event (identifier uint) (owner-address principal) (content-hash (buff 32)))
  (ok (print { 
    event-type: "ip-registered", 
    asset-identifier: identifier, 
    owner-address: owner-address, 
    cryptographic-hash: content-hash 
  }))
)

;; Emits ownership change event to blockchain log
(define-public (emit-transfer-event (identifier uint) (previous-owner principal) (new-owner principal))
  (ok (print { 
    event-type: "ownership-transferred", 
    asset-identifier: identifier, 
    from-address: previous-owner, 
    to-address: new-owner 
  }))
)

;; Emits metadata modification event to blockchain log
(define-public (emit-metadata-event (identifier uint) (modifier-address principal))
  (ok (print { 
    event-type: "metadata-updated", 
    asset-identifier: identifier, 
    modified-by: modifier-address 
  }))
)

;; Emits status modification event to blockchain log
(define-public (emit-status-event (identifier uint) (activation-status bool))
  (ok (print { 
    event-type: "status-changed", 
    asset-identifier: identifier, 
    active-state: activation-status 
  }))
)

;; Emits license creation event to blockchain log
(define-public (emit-license-grant-event (identifier uint) (holder-address principal) (permission-type (string-utf8 64)))
  (ok (print {
    event-type: "license-granted",
    asset-identifier: identifier,
    license-holder: holder-address,
    permission-type: permission-type
  }))
)

;; Emits license cancellation event to blockchain log
(define-public (emit-license-revoke-event (identifier uint) (holder-address principal))
  (ok (print {
    event-type: "license-revoked",
    asset-identifier: identifier,
    license-holder: holder-address
  }))
)

;; Transfers administrative control to new principal
(define-public (update-administrator (new-administrator principal))
  (begin
    (asserts! (caller-is-administrator) ERR-NOT-ADMIN)
    (asserts! (valid-principal-address new-administrator) ERR-INVALID-ADDRESS)
    (var-set administrator-address new-administrator)
    (ok true)
  )
)

;; Modifies registration fee for new assets
(define-public (modify-registration-fee (updated-fee uint))
  (begin
    (asserts! (caller-is-administrator) ERR-NOT-ADMIN)
    (asserts! (<= updated-fee maximum-registration-fee) ERR-FEE-LIMIT-EXCEEDED)
    (var-set asset-registration-cost updated-fee)
    (ok true)
  )
)

;; Creates new intellectual property registration
(define-public (create-asset-registration (content-hash (buff 32)) (metadata-uri (string-utf8 256)))
  (let
    (
      (new-identifier (+ (var-get asset-counter) u1))
      (required-payment (var-get asset-registration-cost))
    )
    (asserts! (is-eq (len content-hash) required-hash-length) ERR-INVALID-HASH-LENGTH)
    (asserts! (not (is-eq content-hash empty-hash)) ERR-EMPTY-HASH-VALUE)
    (asserts! (is-none (map-get? content-hash-index { cryptographic-hash: content-hash })) ERR-DUPLICATE-HASH-ENTRY)
    (asserts! (metadata-provided metadata-uri) ERR-EMPTY-METADATA)
    
    (if (> required-payment u0)
      (unwrap! (stx-transfer? required-payment tx-sender (as-contract tx-sender)) ERR-UNAUTHORIZED-ACCESS)
      true
    )
    
    (map-set digital-assets
      { asset-identifier: new-identifier }
      { 
        original-creator: tx-sender, 
        current-owner: tx-sender,
        registration-height: block-height, 
        cryptographic-hash: content-hash,
        metadata-location: metadata-uri,
        active-status: true
      }
    )
    
    (map-set content-hash-index
      { cryptographic-hash: content-hash }
      { asset-identifier: new-identifier }
    )
    
    (var-set asset-counter new-identifier)
    
    (unwrap! (emit-registration-event new-identifier tx-sender content-hash) ERR-UNAUTHORIZED-ACCESS)
    
    (ok new-identifier)
  )
)

;; Transfers asset ownership to different principal
(define-public (execute-ownership-transfer (identifier uint) (new-owner principal))
  (begin
    (asserts! (asset-identifier-valid identifier) ERR-INVALID-ASSET-ID)
    (asserts! (valid-principal-address new-owner) ERR-INVALID-ADDRESS)
    
    (let
      (
        (asset-record (map-get? digital-assets { asset-identifier: identifier }))
      )
      (asserts! (is-some asset-record) ERR-RECORD-NOT-FOUND)
      (let
        (
          (record-data (unwrap-panic asset-record))
        )
        (asserts! (is-eq tx-sender (get current-owner record-data)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (get active-status record-data) ERR-REVOKED-REGISTRATION)
        
        (map-set digital-assets
          { asset-identifier: identifier }
          (merge record-data { current-owner: new-owner })
        )
        
        (unwrap! (emit-transfer-event identifier tx-sender new-owner) ERR-UNAUTHORIZED-ACCESS)
        
        (ok true)
      )
    )
  )
)

;; Updates metadata reference for asset
(define-public (modify-asset-metadata (identifier uint) (updated-metadata (string-utf8 256)))
  (begin
    (asserts! (asset-identifier-valid identifier) ERR-INVALID-ASSET-ID)
    (asserts! (metadata-provided updated-metadata) ERR-EMPTY-METADATA)
    
    (let
      (
        (asset-record (map-get? digital-assets { asset-identifier: identifier }))
      )
      (asserts! (is-some asset-record) ERR-RECORD-NOT-FOUND)
      (let
        (
          (record-data (unwrap-panic asset-record))
        )
        (asserts! (is-eq tx-sender (get current-owner record-data)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (get active-status record-data) ERR-REVOKED-REGISTRATION)
        
        (map-set digital-assets
          { asset-identifier: identifier }
          (merge record-data { metadata-location: updated-metadata })
        )
        
        (unwrap! (emit-metadata-event identifier tx-sender) ERR-UNAUTHORIZED-ACCESS)
        
        (ok true)
      )
    )
  )
)

;; Changes active status of asset registration
(define-public (update-activation-status (identifier uint) (activation-flag bool))
  (begin
    (asserts! (asset-identifier-valid identifier) ERR-INVALID-ASSET-ID)
    
    (let
      (
        (asset-record (map-get? digital-assets { asset-identifier: identifier }))
      )
      (asserts! (is-some asset-record) ERR-RECORD-NOT-FOUND)
      (let
        (
          (record-data (unwrap-panic asset-record))
        )
        (asserts! (or 
                    (is-eq tx-sender (get current-owner record-data))
                    (caller-is-administrator)
                  ) 
                  ERR-UNAUTHORIZED-ACCESS)
        
        (map-set digital-assets
          { asset-identifier: identifier }
          (merge record-data { active-status: activation-flag })
        )
        
        (unwrap! (emit-status-event identifier activation-flag) ERR-UNAUTHORIZED-ACCESS)
        
        (ok true)
      )
    )
  )
)

;; Issues usage license for asset to principal
(define-public (issue-usage-license 
                (identifier uint) 
                (holder-address principal) 
                (permission-type (string-utf8 64))
                (expiration-block (optional uint))
                (license-terms (string-utf8 256)))
  (begin
    (asserts! (asset-identifier-valid identifier) ERR-INVALID-ASSET-ID)
    (asserts! (valid-principal-address holder-address) ERR-INVALID-ADDRESS)
    (asserts! (license-type-valid permission-type) ERR-EMPTY-METADATA)
    (asserts! (expiration-date-valid expiration-block) ERR-INVALID-ASSET-ID)
    (asserts! (metadata-provided license-terms) ERR-EMPTY-METADATA)
    
    (let
      (
        (asset-record (map-get? digital-assets { asset-identifier: identifier }))
        (existing-license (map-get? usage-licenses { asset-identifier: identifier, license-holder: holder-address }))
      )
      (asserts! (is-some asset-record) ERR-RECORD-NOT-FOUND)
      
      (let
        (
          (record-data (unwrap-panic asset-record))
        )
        (asserts! (is-eq tx-sender (get current-owner record-data)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (get active-status record-data) ERR-REVOKED-REGISTRATION)
        
        (if (is-some existing-license)
          (let ((license-data (unwrap-panic existing-license)))
            (asserts! (not (license-currently-valid license-data)) ERR-LICENSE-ALREADY-EXISTS)
            true
          )
          true
        )
        
        (map-set usage-licenses
          { asset-identifier: identifier, license-holder: holder-address }
          {
            permission-type: permission-type,
            grant-height: block-height,
            expiration-height: expiration-block,
            license-terms: license-terms,
            revocation-status: false
          }
        )
        
        (var-set license-counter (+ (var-get license-counter) u1))
        
        (unwrap! (emit-license-grant-event identifier holder-address permission-type) ERR-UNAUTHORIZED-ACCESS)
        
        (ok true)
      )
    )
  )
)

;; Cancels active license for asset
(define-public (cancel-usage-license (identifier uint) (holder-address principal))
  (begin
    (asserts! (asset-identifier-valid identifier) ERR-INVALID-ASSET-ID)
    (asserts! (valid-principal-address holder-address) ERR-INVALID-ADDRESS)
    
    (let
      (
        (asset-record (map-get? digital-assets { asset-identifier: identifier }))
        (license-record (map-get? usage-licenses { asset-identifier: identifier, license-holder: holder-address }))
      )
      (asserts! (is-some asset-record) ERR-RECORD-NOT-FOUND)
      (asserts! (is-some license-record) ERR-LICENSE-NOT-FOUND)
      
      (let
        (
          (record-data (unwrap-panic asset-record))
          (license-data (unwrap-panic license-record))
        )
        (asserts! (or 
                    (is-eq tx-sender (get current-owner record-data))
                    (caller-is-administrator)
                  ) 
                  ERR-UNAUTHORIZED-ACCESS)
        
        (map-set usage-licenses
          { asset-identifier: identifier, license-holder: holder-address }
          (merge license-data { revocation-status: true })
        )
        
        (unwrap! (emit-license-revoke-event identifier holder-address) ERR-UNAUTHORIZED-ACCESS)
        
        (ok true)
      )
    )
  )
)

;; Processes multiple asset registrations in single transaction
(define-public (process-batch-registration
                (first-hash (buff 32)) (first-metadata (string-utf8 256))
                (second-hash (optional (buff 32))) (second-metadata (optional (string-utf8 256)))
                (third-hash (optional (buff 32))) (third-metadata (optional (string-utf8 256))))
  (let
    (
      (first-identifier (try! (create-asset-registration first-hash first-metadata)))
      (identifier-list (list first-identifier))
    )
    (if (and (is-some second-hash) (is-some second-metadata))
      (let
        (
          (second-identifier (try! (create-asset-registration (unwrap! second-hash (err u0)) (unwrap! second-metadata (err u0)))))
          (updated-list (append identifier-list second-identifier))
        )
        (if (and (is-some third-hash) (is-some third-metadata))
          (let
            (
              (third-identifier (try! (create-asset-registration (unwrap! third-hash (err u0)) (unwrap! third-metadata (err u0)))))
              (final-list (append updated-list third-identifier))
            )
            (ok final-list)
          )
          (ok updated-list)
        )
      )
      (ok identifier-list)
    )
  )
)

;; Retrieves current registration cost
(define-read-only (query-registration-fee)
  (var-get asset-registration-cost)
)

;; Retrieves current administrator address
(define-read-only (query-administrator)
  (var-get administrator-address)
)

;; Retrieves current owner of asset
(define-read-only (query-asset-owner (identifier uint))
  (let
    (
      (asset-record (map-get? digital-assets { asset-identifier: identifier }))
    )
    (if (is-some asset-record)
      (ok (get current-owner (unwrap-panic asset-record)))
      ERR-RECORD-NOT-FOUND
    )
  )
)

;; Retrieves original creator of asset
(define-read-only (query-asset-creator (identifier uint))
  (let
    (
      (asset-record (map-get? digital-assets { asset-identifier: identifier }))
    )
    (if (is-some asset-record)
      (ok (get original-creator (unwrap-panic asset-record)))
      ERR-RECORD-NOT-FOUND
    )
  )
)

;; Retrieves complete asset information
(define-read-only (query-complete-asset-data (identifier uint))
  (let
    (
      (asset-record (map-get? digital-assets { asset-identifier: identifier }))
    )
    (if (is-some asset-record)
      (ok (unwrap-panic asset-record))
      ERR-RECORD-NOT-FOUND
    )
  )
)

;; Verifies hash matches registered content
(define-read-only (verify-content-hash (identifier uint) (content-hash (buff 32)))
  (let
    (
      (asset-record (map-get? digital-assets { asset-identifier: identifier }))
    )
    (if (is-some asset-record)
      (ok (is-eq (get cryptographic-hash (unwrap-panic asset-record)) content-hash))
      ERR-RECORD-NOT-FOUND
    )
  )
)

;; Checks if hash exists in registry
(define-read-only (check-hash-registration (content-hash (buff 32)))
  (is-some (map-get? content-hash-index { cryptographic-hash: content-hash }))
)

;; Retrieves asset identifier by content hash
(define-read-only (lookup-asset-by-hash (content-hash (buff 32)))
  (let
    (
      (hash-record (map-get? content-hash-index { cryptographic-hash: content-hash }))
    )
    (if (is-some hash-record)
      (ok (get asset-identifier (unwrap-panic hash-record)))
      ERR-RECORD-NOT-FOUND
    )
  )
)

;; Checks if asset is currently active
(define-read-only (check-asset-status (identifier uint))
  (let
    (
      (asset-record (map-get? digital-assets { asset-identifier: identifier }))
    )
    (if (is-some asset-record)
      (ok (get active-status (unwrap-panic asset-record)))
      ERR-RECORD-NOT-FOUND
    )
  )
)

;; Returns total registered asset count
(define-read-only (query-total-registered-assets)
  (var-get asset-counter)
)

;; Retrieves license information for holder
(define-read-only (query-license-information (identifier uint) (holder-address principal))
  (let
    (
      (license-record (map-get? usage-licenses { asset-identifier: identifier, license-holder: holder-address }))
    )
    (if (is-some license-record)
      (ok (unwrap-panic license-record))
      ERR-LICENSE-NOT-FOUND
    )
  )
)

;; Checks if principal holds valid license
(define-read-only (verify-license-validity (identifier uint) (holder-address principal))
  (let
    (
      (license-record (map-get? usage-licenses { asset-identifier: identifier, license-holder: holder-address }))
    )
    (if (is-some license-record)
      (ok (license-currently-valid (unwrap-panic license-record)))
      (ok false)
    )
  )
)

;; Returns total licenses issued count
(define-read-only (query-total-issued-licenses)
  (var-get license-counter)
)