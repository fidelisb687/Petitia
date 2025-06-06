(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_PETITION_NOT_FOUND (err u101))
(define-constant ERR_PETITION_CLOSED (err u102))
(define-constant ERR_ALREADY_SIGNED (err u103))
(define-constant ERR_INVALID_PETITION (err u104))
(define-constant ERR_EMPTY_TITLE (err u105))
(define-constant ERR_EMPTY_DESCRIPTION (err u106))

(define-data-var petition-counter uint u0)

(define-map petitions
  { petition-id: uint }
  {
    creator: principal,
    title: (string-ascii 200),
    description: (string-ascii 1000),
    target-signatures: uint,
    current-signatures: uint,
    created-at: uint,
    deadline: uint,
    is-active: bool
  }
)

(define-map signatures
  { petition-id: uint, signer: principal }
  {
    signed-at: uint,
    comment: (optional (string-ascii 500))
  }
)

(define-map user-signatures
  { signer: principal }
  { petition-ids: (list 100 uint) }
)

(define-map petition-signers
  { petition-id: uint }
  { signers: (list 1000 principal) }
)

(define-public (create-petition (title (string-ascii 200)) (description (string-ascii 1000)) (target-signatures uint) (duration-blocks uint))
  (let
    (
      (petition-id (+ (var-get petition-counter) u1))
      (current-block stacks-block-height)
      (deadline (+ current-block duration-blocks))
    )
    (asserts! (> (len title) u0) ERR_EMPTY_TITLE)
    (asserts! (> (len description) u0) ERR_EMPTY_DESCRIPTION)
    (asserts! (> target-signatures u0) ERR_INVALID_PETITION)
    (asserts! (> duration-blocks u0) ERR_INVALID_PETITION)
    
    (map-set petitions
      { petition-id: petition-id }
      {
        creator: tx-sender,
        title: title,
        description: description,
        target-signatures: target-signatures,
        current-signatures: u0,
        created-at: current-block,
        deadline: deadline,
        is-active: true
      }
    )
    
    (var-set petition-counter petition-id)
    (ok petition-id)
  )
)

(define-public (sign-petition (petition-id uint) (comment (optional (string-ascii 500))))
  (let
    (
      (petition (unwrap! (map-get? petitions { petition-id: petition-id }) ERR_PETITION_NOT_FOUND))
      (current-block stacks-block-height)
      (current-signers (default-to (list) (get signers (map-get? petition-signers { petition-id: petition-id }))))
      (user-petition-list (default-to (list) (get petition-ids (map-get? user-signatures { signer: tx-sender }))))
    )
    (asserts! (get is-active petition) ERR_PETITION_CLOSED)
    (asserts! (< current-block (get deadline petition)) ERR_PETITION_CLOSED)
    (asserts! (is-none (map-get? signatures { petition-id: petition-id, signer: tx-sender })) ERR_ALREADY_SIGNED)
    
    (map-set signatures
      { petition-id: petition-id, signer: tx-sender }
      {
        signed-at: current-block,
        comment: comment
      }
    )
    
    (map-set petition-signers
      { petition-id: petition-id }
      { signers: (unwrap! (as-max-len? (append current-signers tx-sender) u1000) ERR_INVALID_PETITION) }
    )
    
    (map-set user-signatures
      { signer: tx-sender }
      { petition-ids: (unwrap! (as-max-len? (append user-petition-list petition-id) u100) ERR_INVALID_PETITION) }
    )
    
    (map-set petitions
      { petition-id: petition-id }
      (merge petition { current-signatures: (+ (get current-signatures petition) u1) })
    )
    
    (ok true)
  )
)

(define-public (close-petition (petition-id uint))
  (let
    (
      (petition (unwrap! (map-get? petitions { petition-id: petition-id }) ERR_PETITION_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get creator petition)) ERR_NOT_AUTHORIZED)
    (asserts! (get is-active petition) ERR_PETITION_CLOSED)
    
    (map-set petitions
      { petition-id: petition-id }
      (merge petition { is-active: false })
    )
    
    (ok true)
  )
)

(define-read-only (get-petition (petition-id uint))
  (map-get? petitions { petition-id: petition-id })
)

(define-read-only (get-petition-count)
  (var-get petition-counter)
)

(define-read-only (get-signature (petition-id uint) (signer principal))
  (map-get? signatures { petition-id: petition-id, signer: signer })
)

(define-read-only (has-signed (petition-id uint) (signer principal))
  (is-some (map-get? signatures { petition-id: petition-id, signer: signer }))
)

(define-read-only (get-petition-signers (petition-id uint))
  (default-to (list) (get signers (map-get? petition-signers { petition-id: petition-id })))
)

(define-read-only (get-user-signatures (signer principal))
  (default-to (list) (get petition-ids (map-get? user-signatures { signer: signer })))
)

(define-read-only (is-petition-successful (petition-id uint))
  (match (map-get? petitions { petition-id: petition-id })
    petition (>= (get current-signatures petition) (get target-signatures petition))
    false
  )
)

(define-read-only (is-petition-expired (petition-id uint))
  (match (map-get? petitions { petition-id: petition-id })
    petition (>= stacks-block-height (get deadline petition))
    true
  )
)

(define-read-only (get-petition-status (petition-id uint))
  (match (map-get? petitions { petition-id: petition-id })
    petition
      (if (not (get is-active petition))
        "closed"
        (if (>= stacks-block-height (get deadline petition))
          "expired"
          (if (>= (get current-signatures petition) (get target-signatures petition))
            "successful"
            "active"
          )
        )
      )
    "not-found"
  )
)

(define-read-only (get-petition-progress (petition-id uint))
  (match (map-get? petitions { petition-id: petition-id })
    petition
      {
        current: (get current-signatures petition),
        target: (get target-signatures petition),
        percentage: (/ (* (get current-signatures petition) u100) (get target-signatures petition))
      }
    { current: u0, target: u0, percentage: u0 }
  )
)