;; ============================================================
;; Claridex - On-chain Contract Registry & Event Index
;; A decentralized indexer registry on the Stacks blockchain
;; ============================================================

;; -------------------------------------------------------
;; Constants
;; -------------------------------------------------------
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-OWNER (err u100))
(define-constant ERR-ALREADY-REGISTERED (err u101))
(define-constant ERR-NOT-FOUND (err u102))
(define-constant ERR-INVALID-INPUT (err u103))
(define-constant ERR-NOT-AUTHORIZED (err u104))
(define-constant ERR-PAUSED (err u105))

;; -------------------------------------------------------
;; Data Variables
;; -------------------------------------------------------

;; Tracks total number of registered contracts
(define-data-var total-contracts uint u0)

;; Tracks total number of indexed events
(define-data-var total-events uint u0)

;; Pause switch for emergency stop
(define-data-var is-paused bool false)

;; -------------------------------------------------------
;; Data Maps
;; -------------------------------------------------------

;; Registry of indexed contracts
;; key: contract principal
;; value: metadata about the contract
(define-map contract-registry
  principal
  {
    owner: principal,
    name: (string-ascii 64),
    description: (string-ascii 256),
    abi-hash: (buff 32),        ;; SHA256 hash of the contract ABI
    registered-at: uint,        ;; block height
    active: bool,
    event-count: uint
  }
)

;; Index of events emitted by registered contracts
;; key: { contract, event-id }
(define-map event-index
  { contract: principal, event-id: uint }
  {
    event-name: (string-ascii 64),
    block-height: uint,
    tx-sender: principal,
    payload-hash: (buff 32)     ;; hash of the serialized event payload
  }
)

;; Tracks the next event ID per contract
(define-map contract-event-nonce principal uint)

;; Authorized indexer nodes that can write events
(define-map authorized-indexers principal bool)

;; -------------------------------------------------------
;; Private Helpers
;; -------------------------------------------------------

(define-private (is-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-indexer)
  (default-to false (map-get? authorized-indexers tx-sender))
)

(define-private (get-next-event-id (contract principal))
  (let ((current (default-to u0 (map-get? contract-event-nonce contract))))
    (begin
      (map-set contract-event-nonce contract (+ current u1))
      current
    )
  )
)

;; -------------------------------------------------------
;; Admin Functions
;; -------------------------------------------------------

;; Pause / unpause the contract
(define-public (set-paused (paused bool))
  (begin
    (asserts! (is-owner) ERR-NOT-OWNER)
    (var-set is-paused paused)
    (ok paused)
  )
)

;; Add an authorized indexer node
(define-public (authorize-indexer (indexer principal))
  (begin
    (asserts! (is-owner) ERR-NOT-OWNER)
    (map-set authorized-indexers indexer true)
    (ok true)
  )
)

;; Remove an authorized indexer node
(define-public (revoke-indexer (indexer principal))
  (begin
    (asserts! (is-owner) ERR-NOT-OWNER)
    (map-delete authorized-indexers indexer)
    (ok true)
  )
)

;; -------------------------------------------------------
;; Contract Registry Functions
;; -------------------------------------------------------

;; Register a contract for indexing
(define-public (register-contract
    (contract principal)
    (name (string-ascii 64))
    (description (string-ascii 256))
    (abi-hash (buff 32))
  )
  (begin
    (asserts! (not (var-get is-paused)) ERR-PAUSED)
    (asserts! (is-none (map-get? contract-registry contract)) ERR-ALREADY-REGISTERED)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)

    (map-set contract-registry contract {
      owner: tx-sender,
      name: name,
      description: description,
      abi-hash: abi-hash,
      registered-at: stacks-block-height,
      active: true,
      event-count: u0
    })

    (var-set total-contracts (+ (var-get total-contracts) u1))
    (print { event: "contract-registered", contract: contract, owner: tx-sender, block: stacks-block-height })
    (ok true)
  )
)

;; Update contract metadata (owner only)
(define-public (update-contract
    (contract principal)
    (description (string-ascii 256))
    (abi-hash (buff 32))
  )
  (let ((entry (unwrap! (map-get? contract-registry contract) ERR-NOT-FOUND)))
    (begin
      (asserts! (not (var-get is-paused)) ERR-PAUSED)
      (asserts! (is-eq tx-sender (get owner entry)) ERR-NOT-AUTHORIZED)

      (map-set contract-registry contract (merge entry {
        description: description,
        abi-hash: abi-hash
      }))

      (print { event: "contract-updated", contract: contract, block: stacks-block-height })
      (ok true)
    )
  )
)

;; Deactivate a contract from indexing
(define-public (deactivate-contract (contract principal))
  (let ((entry (unwrap! (map-get? contract-registry contract) ERR-NOT-FOUND)))
    (begin
      (asserts! (or (is-owner) (is-eq tx-sender (get owner entry))) ERR-NOT-AUTHORIZED)
      (map-set contract-registry contract (merge entry { active: false }))
      (print { event: "contract-deactivated", contract: contract, block: stacks-block-height })
      (ok true)
    )
  )
)

;; -------------------------------------------------------
;; Event Indexing Functions
;; -------------------------------------------------------

;; Index a new event for a registered contract
;; Called by authorized indexer nodes off-chain
(define-public (index-event
    (contract principal)
    (event-name (string-ascii 64))
    (payload-hash (buff 32))
  )
  (let (
    (entry (unwrap! (map-get? contract-registry contract) ERR-NOT-FOUND))
    (event-id (get-next-event-id contract))
  )
    (begin
      (asserts! (not (var-get is-paused)) ERR-PAUSED)
      (asserts! (is-indexer) ERR-NOT-AUTHORIZED)
      (asserts! (get active entry) ERR-NOT-FOUND)
      (asserts! (> (len event-name) u0) ERR-INVALID-INPUT)

      (map-set event-index
        { contract: contract, event-id: event-id }
        {
          event-name: event-name,
          block-height: stacks-block-height,
          tx-sender: tx-sender,
          payload-hash: payload-hash
        }
      )

      ;; Update event count on registry entry
      (map-set contract-registry contract (merge entry {
        event-count: (+ (get event-count entry) u1)
      }))

      (var-set total-events (+ (var-get total-events) u1))
      (print {
        event: "event-indexed",
        contract: contract,
        event-id: event-id,
        event-name: event-name,
        block: stacks-block-height
      })
      (ok event-id)
    )
  )
)

;; -------------------------------------------------------
;; Read-Only Functions
;; -------------------------------------------------------

;; Get contract registry entry
(define-read-only (get-contract (contract principal))
  (map-get? contract-registry contract)
)

;; Get a specific indexed event
(define-read-only (get-event (contract principal) (event-id uint))
  (map-get? event-index { contract: contract, event-id: event-id })
)

;; Get total registered contracts
(define-read-only (get-total-contracts)
  (var-get total-contracts)
)

;; Get total indexed events
(define-read-only (get-total-events)
  (var-get total-events)
)

;; Get the current event nonce for a contract
(define-read-only (get-event-nonce (contract principal))
  (default-to u0 (map-get? contract-event-nonce contract))
)

;; Check if an address is an authorized indexer
(define-read-only (is-authorized-indexer (indexer principal))
  (default-to false (map-get? authorized-indexers indexer))
)

;; Check if contract is paused
(define-read-only (get-paused)
  (var-get is-paused)
)
