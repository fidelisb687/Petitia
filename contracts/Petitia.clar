(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_PETITION_NOT_FOUND (err u101))
(define-constant ERR_PETITION_CLOSED (err u102))
(define-constant ERR_ALREADY_SIGNED (err u103))
(define-constant ERR_INVALID_PETITION (err u104))
(define-constant ERR_EMPTY_TITLE (err u105))
(define-constant ERR_EMPTY_DESCRIPTION (err u106))
(define-constant ERR_MILESTONE_NOT_FOUND (err u107))
(define-constant ERR_MILESTONE_ALREADY_EXISTS (err u108))
(define-constant ERR_MILESTONE_NOT_REACHED (err u109))
(define-constant ERR_REWARD_ALREADY_CLAIMED (err u110))
(define-constant ERR_INVALID_MILESTONE (err u111))
(define-constant ERR_INSUFFICIENT_BALANCE (err u112))
(define-constant ERR_NOT_VERIFIER (err u113))
(define-constant ERR_INVALID_VERIFICATION_LEVEL (err u114))
(define-constant ERR_ALREADY_VERIFIED (err u115))
(define-constant ERR_VERIFICATION_NOT_FOUND (err u116))
(define-constant ERR_INSUFFICIENT_REPUTATION (err u117))
(define-constant ERR_VERIFIER_ALREADY_EXISTS (err u118))

(define-data-var petition-counter uint u0)
(define-data-var milestone-counter uint u0)
(define-data-var reward-pool uint u0)
(define-data-var verifier-counter uint u0)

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
    is-active: bool,
    verification-level: uint,
    verified-by: (optional principal),
    verification-timestamp: (optional uint)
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

(define-map petition-milestones
  { petition-id: uint, milestone-id: uint }
  {
    signature-threshold: uint,
    reward-amount: uint,
    description: (string-ascii 300),
    is-achieved: bool,
    achieved-at: (optional uint)
  }
)

(define-map milestone-participants
  { petition-id: uint, milestone-id: uint }
  { participants: (list 1000 principal) }
)

(define-map user-milestone-rewards
  { user: principal, petition-id: uint, milestone-id: uint }
  {
    reward-amount: uint,
    claimed-at: uint
  }
)

(define-map petition-milestone-count
  { petition-id: uint }
  { count: uint }
)

;; Verification system maps
(define-map verifiers
  { verifier: principal }
  {
    verification-level: uint,
    reputation-score: uint,
    verified-count: uint,
    active: bool,
    registered-at: uint
  }
)

(define-map creator-reputation
  { creator: principal }
  {
    total-petitions: uint,
    successful-petitions: uint,
    reputation-score: uint,
    verification-level: uint,
    trust-score: uint
  }
)

(define-map petition-verifications
  { petition-id: uint }
  {
    verification-requests: (list 10 principal),
    verification-level: uint,
    verified-by: (optional principal),
    verification-timestamp: (optional uint),
    verification-notes: (optional (string-ascii 500))
  }
)

(define-map verification-challenges
  { petition-id: uint, challenger: principal }
  {
    challenge-reason: (string-ascii 300),
    challenge-timestamp: uint,
    resolved: bool,
    resolution: (optional (string-ascii 300))
  }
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
        is-active: true,
        verification-level: u0,
        verified-by: none,
        verification-timestamp: none
      }
    )
    
    (var-set petition-counter petition-id)
    (map-set petition-milestone-count { petition-id: petition-id } { count: u0 })
    
    ;; Initialize petition verification data
    (map-set petition-verifications
      { petition-id: petition-id }
      {
        verification-requests: (list),
        verification-level: u0,
        verified-by: none,
        verification-timestamp: none,
        verification-notes: none
      }
    )
    
    ;; Update creator reputation
    (unwrap-panic (update-creator-reputation tx-sender petition-id false))
    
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
    
    (unwrap-panic (check-and-complete-milestones petition-id (+ (get current-signatures petition) u1)))
    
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

;; Verification and reputation system functions
(define-public (register-verifier (verification-level uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (<= verification-level u3) ERR_INVALID_VERIFICATION_LEVEL)
    (asserts! (is-none (map-get? verifiers { verifier: tx-sender })) ERR_VERIFIER_ALREADY_EXISTS)
    
    (map-set verifiers
      { verifier: tx-sender }
      {
        verification-level: verification-level,
        reputation-score: u100,
        verified-count: u0,
        active: true,
        registered-at: stacks-block-height
      }
    )
    
    (var-set verifier-counter (+ (var-get verifier-counter) u1))
    (ok true)
  )
)

(define-public (verify-petition (petition-id uint) (verification-level uint) (verification-notes (optional (string-ascii 500))))
  (let
    (
      (petition (unwrap! (map-get? petitions { petition-id: petition-id }) ERR_PETITION_NOT_FOUND))
      (verifier-data (unwrap! (map-get? verifiers { verifier: tx-sender }) ERR_NOT_VERIFIER))
      (current-verification (unwrap! (map-get? petition-verifications { petition-id: petition-id }) ERR_VERIFICATION_NOT_FOUND))
    )
    (asserts! (get active verifier-data) ERR_NOT_VERIFIER)
    (asserts! (>= (get verification-level verifier-data) verification-level) ERR_INVALID_VERIFICATION_LEVEL)
    (asserts! (<= verification-level u3) ERR_INVALID_VERIFICATION_LEVEL)
    (asserts! (< (get verification-level current-verification) verification-level) ERR_ALREADY_VERIFIED)
    
    ;; Update petition verification
    (map-set petition-verifications
      { petition-id: petition-id }
      (merge current-verification {
        verification-level: verification-level,
        verified-by: (some tx-sender),
        verification-timestamp: (some stacks-block-height),
        verification-notes: verification-notes
      })
    )
    
    ;; Update petition data
    (map-set petitions
      { petition-id: petition-id }
      (merge petition {
        verification-level: verification-level,
        verified-by: (some tx-sender),
        verification-timestamp: (some stacks-block-height)
      })
    )
    
    ;; Update verifier stats
    (map-set verifiers
      { verifier: tx-sender }
      (merge verifier-data {
        verified-count: (+ (get verified-count verifier-data) u1),
        reputation-score: (+ (get reputation-score verifier-data) (* verification-level u10))
      })
    )
    
    (ok true)
  )
)

(define-public (challenge-verification (petition-id uint) (reason (string-ascii 300)))
  (let
    (
      (petition (unwrap! (map-get? petitions { petition-id: petition-id }) ERR_PETITION_NOT_FOUND))
    )
    (asserts! (> (get verification-level petition) u0) ERR_VERIFICATION_NOT_FOUND)
    (asserts! (> (len reason) u0) ERR_INVALID_VERIFICATION_LEVEL)
    
    (map-set verification-challenges
      { petition-id: petition-id, challenger: tx-sender }
      {
        challenge-reason: reason,
        challenge-timestamp: stacks-block-height,
        resolved: false,
        resolution: none
      }
    )
    
    (ok true)
  )
)

(define-private (update-creator-reputation (creator principal) (petition-id uint) (successful bool))
  (let
    (
      (current-rep (default-to {
        total-petitions: u0,
        successful-petitions: u0,
        reputation-score: u50,
        verification-level: u0,
        trust-score: u50
      } (map-get? creator-reputation { creator: creator })))
      (new-total (+ (get total-petitions current-rep) u1))
      (new-successful (if successful (+ (get successful-petitions current-rep) u1) (get successful-petitions current-rep)))
      (success-rate (if (> new-total u0) (/ (* new-successful u100) new-total) u0))
      (new-reputation (+ u50 (/ success-rate u2)))
      (new-trust-score (+ (* success-rate u3) (* new-reputation u2)))
    )
    
    (map-set creator-reputation
      { creator: creator }
      {
        total-petitions: new-total,
        successful-petitions: new-successful,
        reputation-score: new-reputation,
        verification-level: (if (> new-reputation u80) u1 u0),
        trust-score: (if (> new-trust-score u300) u300 new-trust-score)
      }
    )
    
    (ok true)
  )
)

(define-public (create-milestone (petition-id uint) (signature-threshold uint) (reward-amount uint) (description (string-ascii 300)))
  (let
    (
      (petition (unwrap! (map-get? petitions { petition-id: petition-id }) ERR_PETITION_NOT_FOUND))
      (current-milestone-count (default-to u0 (get count (map-get? petition-milestone-count { petition-id: petition-id }))))
      (milestone-id (+ current-milestone-count u1))
    )
    (asserts! (is-eq tx-sender (get creator petition)) ERR_NOT_AUTHORIZED)
    (asserts! (get is-active petition) ERR_PETITION_CLOSED)
    (asserts! (> signature-threshold u0) ERR_INVALID_MILESTONE)
    (asserts! (< signature-threshold (get target-signatures petition)) ERR_INVALID_MILESTONE)
    (asserts! (> (len description) u0) ERR_INVALID_MILESTONE)
    (asserts! (is-none (map-get? petition-milestones { petition-id: petition-id, milestone-id: milestone-id })) ERR_MILESTONE_ALREADY_EXISTS)
    
    (map-set petition-milestones
      { petition-id: petition-id, milestone-id: milestone-id }
      {
        signature-threshold: signature-threshold,
        reward-amount: reward-amount,
        description: description,
        is-achieved: false,
        achieved-at: none
      }
    )
    
    (map-set petition-milestone-count
      { petition-id: petition-id }
      { count: milestone-id }
    )
    
    (var-set milestone-counter (+ (var-get milestone-counter) u1))
    (var-set reward-pool (+ (var-get reward-pool) reward-amount))
    
    (ok milestone-id)
  )
)

(define-public (fund-reward-pool (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_MILESTONE)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set reward-pool (+ (var-get reward-pool) amount))
    (ok true)
  )
)

(define-private (check-and-complete-milestones (petition-id uint) (current-signatures uint))
  (let
    (
      (milestone-count (default-to u0 (get count (map-get? petition-milestone-count { petition-id: petition-id }))))
    )
    (fold check-milestone-completion (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10) { petition-id: petition-id, current-signatures: current-signatures, milestone-count: milestone-count })
    (ok true)
  )
)

(define-private (check-milestone-completion (milestone-id uint) (ctx { petition-id: uint, current-signatures: uint, milestone-count: uint }))
  (let
    (
      (petition-id (get petition-id ctx))
      (current-signatures (get current-signatures ctx))
      (milestone-count (get milestone-count ctx))
    )
    (if (and (<= milestone-id milestone-count) (> milestone-id u0))
      (match (map-get? petition-milestones { petition-id: petition-id, milestone-id: milestone-id })
        milestone
          (if (and (not (get is-achieved milestone))
                   (>= current-signatures (get signature-threshold milestone)))
            (begin
              (map-set petition-milestones
                { petition-id: petition-id, milestone-id: milestone-id }
                (merge milestone { is-achieved: true, achieved-at: (some stacks-block-height) })
              )
              (unwrap-panic (distribute-milestone-rewards petition-id milestone-id))
              ctx
            )
            ctx
          )
        ctx
      )
      ctx
    )
  )
)

(define-private (distribute-milestone-rewards (petition-id uint) (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? petition-milestones { petition-id: petition-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
      (reward-amount (get reward-amount milestone))
      (signers (get signers (unwrap! (map-get? petition-signers { petition-id: petition-id }) (ok true))))
      (num-signers (len signers))
    )
    (if (> num-signers u0)
      (let
        (
          (reward-per-user (/ reward-amount num-signers))
        )
        (if (> reward-per-user u0)
          (begin
            (map-set milestone-participants
              { petition-id: petition-id, milestone-id: milestone-id }
              { participants: signers }
            )
            (fold mark-user-reward signers { petition-id: petition-id, milestone-id: milestone-id, reward-amount: reward-per-user })
            (ok true)
          )
          (ok true)
        )
      )
      (ok true)
    )
  )
)

(define-private (mark-user-reward (user principal) (ctx { petition-id: uint, milestone-id: uint, reward-amount: uint }))
  (let
    (
      (petition-id (get petition-id ctx))
      (milestone-id (get milestone-id ctx))
      (reward-amount (get reward-amount ctx))
    )
    (map-set user-milestone-rewards
      { user: user, petition-id: petition-id, milestone-id: milestone-id }
      {
        reward-amount: reward-amount,
        claimed-at: stacks-block-height
      }
    )
    ctx
  )
)

(define-public (claim-milestone-reward (petition-id uint) (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? petition-milestones { petition-id: petition-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
      (user-reward (unwrap! (map-get? user-milestone-rewards { user: tx-sender, petition-id: petition-id, milestone-id: milestone-id }) ERR_REWARD_ALREADY_CLAIMED))
      (reward-amount (get reward-amount user-reward))
    )
    (asserts! (get is-achieved milestone) ERR_MILESTONE_NOT_REACHED)
    (asserts! (>= (var-get reward-pool) reward-amount) ERR_INSUFFICIENT_BALANCE)
    
    (try! (as-contract (stx-transfer? reward-amount tx-sender tx-sender)))
    (var-set reward-pool (- (var-get reward-pool) reward-amount))
    
    (map-delete user-milestone-rewards { user: tx-sender, petition-id: petition-id, milestone-id: milestone-id })
    
    (ok reward-amount)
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

(define-read-only (get-milestone (petition-id uint) (milestone-id uint))
  (map-get? petition-milestones { petition-id: petition-id, milestone-id: milestone-id })
)

(define-read-only (get-petition-milestones (petition-id uint))
  (let
    (
      (milestone-count (default-to u0 (get count (map-get? petition-milestone-count { petition-id: petition-id }))))
    )
    (map get-milestone-data (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10))
  )
)

(define-private (get-milestone-data (milestone-id uint))
  (let
    (
      (petition-id u1)
    )
    (map-get? petition-milestones { petition-id: petition-id, milestone-id: milestone-id })
  )
)

(define-read-only (get-user-milestone-reward (user principal) (petition-id uint) (milestone-id uint))
  (map-get? user-milestone-rewards { user: user, petition-id: petition-id, milestone-id: milestone-id })
)

(define-read-only (get-milestone-participants (petition-id uint) (milestone-id uint))
  (default-to (list) (get participants (map-get? milestone-participants { petition-id: petition-id, milestone-id: milestone-id })))
)

(define-read-only (get-total-milestone-count)
  (var-get milestone-counter)
)

(define-read-only (get-reward-pool-balance)
  (var-get reward-pool)
)

(define-read-only (get-petition-milestone-count (petition-id uint))
  (default-to u0 (get count (map-get? petition-milestone-count { petition-id: petition-id })))
)

(define-read-only (is-milestone-achieved (petition-id uint) (milestone-id uint))
  (match (map-get? petition-milestones { petition-id: petition-id, milestone-id: milestone-id })
    milestone (get is-achieved milestone)
    false
  )
)

(define-read-only (get-milestone-progress (petition-id uint) (milestone-id uint))
  (match (map-get? petition-milestones { petition-id: petition-id, milestone-id: milestone-id })
    milestone
      (let
        (
          (petition (unwrap! (map-get? petitions { petition-id: petition-id }) { current: u0, threshold: u0, percentage: u0, achieved: false }))
          (current-sigs (get current-signatures petition))
          (threshold (get signature-threshold milestone))
        )
        {
          current: current-sigs,
          threshold: threshold,
          percentage: (if (> threshold u0) (/ (* current-sigs u100) threshold) u0),
          achieved: (get is-achieved milestone)
        }
      )
    { current: u0, threshold: u0, percentage: u0, achieved: false }
  )
)

(define-read-only (get-user-available-rewards (user principal))
  (let
    (
      (user-petitions (get-user-signatures user))
    )
    (get total-rewards (fold calculate-user-rewards user-petitions { user: user, total-rewards: u0 }))
  )
)

(define-private (calculate-user-rewards (petition-id uint) (ctx { user: principal, total-rewards: uint }))
  (let
    (
      (user (get user ctx))
      (current-total (get total-rewards ctx))
      (milestone-count (get-petition-milestone-count petition-id))
    )
    { user: user, total-rewards: (get total (fold sum-milestone-rewards (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10) { user: user, petition-id: petition-id, total: current-total, max-milestones: milestone-count })) }
  )
)

(define-private (sum-milestone-rewards (milestone-id uint) (ctx { user: principal, petition-id: uint, total: uint, max-milestones: uint }))
  (let
    (
      (user (get user ctx))
      (petition-id (get petition-id ctx))
      (current-total (get total ctx))
      (max-milestones (get max-milestones ctx))
    )
    (if (<= milestone-id max-milestones)
      (match (map-get? user-milestone-rewards { user: user, petition-id: petition-id, milestone-id: milestone-id })
        reward
          (merge ctx { total: (+ current-total (get reward-amount reward)) })
        ctx
      )
      ctx
    )
  )
)

;; Verification and reputation read-only functions
(define-read-only (get-verifier (verifier principal))
  (map-get? verifiers { verifier: verifier })
)

(define-read-only (get-petition-verification (petition-id uint))
  (map-get? petition-verifications { petition-id: petition-id })
)

(define-read-only (get-creator-reputation (creator principal))
  (map-get? creator-reputation { creator: creator })
)

(define-read-only (get-verification-challenge (petition-id uint) (challenger principal))
  (map-get? verification-challenges { petition-id: petition-id, challenger: challenger })
)

(define-read-only (is-petition-verified (petition-id uint) (min-level uint))
  (match (map-get? petitions { petition-id: petition-id })
    petition (>= (get verification-level petition) min-level)
    false
  )
)

(define-read-only (get-creator-trust-score (creator principal))
  (match (map-get? creator-reputation { creator: creator })
    reputation (get trust-score reputation)
    u50
  )
)

(define-read-only (get-petition-trust-level (petition-id uint))
  (match (map-get? petitions { petition-id: petition-id })
    petition
      (let
        (
          (creator-rep (get-creator-trust-score (get creator petition)))
          (verification-bonus (* (get verification-level petition) u20))
          (total-trust (+ creator-rep verification-bonus))
        )
        {
          creator-trust: creator-rep,
          verification-level: (get verification-level petition),
          total-trust: total-trust,
          trust-tier: (if (>= total-trust u200) "high" (if (>= total-trust u100) "medium" "low"))
        }
      )
    { creator-trust: u50, verification-level: u0, total-trust: u50, trust-tier: "low" }
  )
)

(define-read-only (get-verifier-stats (verifier principal))
  (match (map-get? verifiers { verifier: verifier })
    verifier-data
      {
        verification-level: (get verification-level verifier-data),
        reputation-score: (get reputation-score verifier-data),
        verified-count: (get verified-count verifier-data),
        active: (get active verifier-data),
        efficiency: (if (> (get verified-count verifier-data) u0)
                      (/ (get reputation-score verifier-data) (get verified-count verifier-data))
                      u0)
      }
    { verification-level: u0, reputation-score: u0, verified-count: u0, active: false, efficiency: u0 }
  )
)

(define-read-only (get-verification-requirements (verification-level uint))
  (if (is-eq verification-level u1)
    { min-creator-trust: u60, min-verifier-level: u1, description: "Community verified" }
    (if (is-eq verification-level u2)
      { min-creator-trust: u80, min-verifier-level: u2, description: "Expert verified" }
      (if (is-eq verification-level u3)
        { min-creator-trust: u100, min-verifier-level: u3, description: "Official verified" }
        { min-creator-trust: u0, min-verifier-level: u0, description: "Unverified" }
      )
    )
  )
)

(define-read-only (can-verify-petition (verifier principal) (petition-id uint) (target-level uint))
  (let
    (
      (verifier-data (unwrap! (map-get? verifiers { verifier: verifier }) false))
      (petition (unwrap! (map-get? petitions { petition-id: petition-id }) false))
      (creator-trust (get-creator-trust-score (get creator petition)))
      (requirements (get-verification-requirements target-level))
    )
    (and
      (get active verifier-data)
      (>= (get verification-level verifier-data) target-level)
      (>= creator-trust (get min-creator-trust requirements))
      (< (get verification-level petition) target-level)
    )
  )
)

(define-read-only (get-total-verifiers)
  (var-get verifier-counter)
)

