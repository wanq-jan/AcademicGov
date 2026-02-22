;; title: AcademicGov
;; version: 1.0.0
;; summary: Institutional policy governance with community participation and escrow-locked implementation
;; description:
;;   A decentralized governance system for academic institutions enabling community-driven
;;   policy proposals, democratic voting with quorum enforcement, and escrow-secured
;;   implementation commitments for approved academic decisions.

;; ============================================================
;; CONSTANTS
;; ============================================================

;; Contract deployer - has elevated privileges to bootstrap the system
(define-constant CONTRACT-OWNER tx-sender)

;; ---- Error codes ----
(define-constant ERR-NOT-AUTHORIZED      (err u100))
(define-constant ERR-ALREADY-REGISTERED  (err u101))
(define-constant ERR-NOT-REGISTERED      (err u102))
(define-constant ERR-PROPOSAL-NOT-FOUND  (err u103))
(define-constant ERR-INVALID-STATUS      (err u104))
(define-constant ERR-ALREADY-VOTED       (err u105))
(define-constant ERR-VOTING-CLOSED       (err u106))
(define-constant ERR-VOTING-ACTIVE       (err u107))
(define-constant ERR-ESCROW-NOT-FUNDED   (err u108))
(define-constant ERR-LOCK-PERIOD-ACTIVE  (err u109))
(define-constant ERR-INVALID-VOTE-TYPE   (err u110))
(define-constant ERR-INVALID-ROLE        (err u111))
(define-constant ERR-SELF-VOTE           (err u112))
(define-constant ERR-INVALID-AMOUNT      (err u113))

;; ---- Member roles ----
(define-constant ROLE-STUDENT       u0)
(define-constant ROLE-FACULTY       u1)
(define-constant ROLE-ADMINISTRATOR u2)

;; ---- Proposal lifecycle statuses ----
(define-constant STATUS-PENDING     u0) ;; Submitted, not yet open for voting
(define-constant STATUS-ACTIVE      u1) ;; Voting period is open
(define-constant STATUS-APPROVED    u2) ;; Passed the vote, awaiting escrow
(define-constant STATUS-REJECTED    u3) ;; Failed to meet quorum or threshold
(define-constant STATUS-ESCROWED    u4) ;; Escrow funded, in time-lock window
(define-constant STATUS-IMPLEMENTED u5) ;; Successfully enacted
(define-constant STATUS-CANCELLED   u6) ;; Withdrawn before implementation

;; ---- Vote types ----
(define-constant VOTE-FOR     u1)
(define-constant VOTE-AGAINST u2)
(define-constant VOTE-ABSTAIN u3)

;; ---- Governance parameters ----
;; Voting period: ~10 days at ~10 min/block on Stacks
(define-constant VOTING-PERIOD-BLOCKS u1440)
;; Escrow time-lock after approval: ~2 days (allows community review before enactment)
(define-constant ESCROW-LOCK-BLOCKS   u288)
;; Minimum participation rate required for a vote to be valid (30%)
(define-constant QUORUM-PERCENTAGE    u30)
;; Minimum approval rate among for/against votes required to pass (60%)
(define-constant APPROVAL-THRESHOLD   u60)
;; Minimum escrow deposit in microSTX (1 STX) to signal implementation commitment
(define-constant MIN-ESCROW-AMOUNT    u1000000)

;; ============================================================
;; DATA VARIABLES
;; ============================================================

;; Auto-incrementing counters
(define-data-var proposal-count uint u0)
(define-data-var member-count   uint u0)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Community member registry
(define-map members
  principal
  {
    role:           uint,   ;; ROLE-STUDENT | ROLE-FACULTY | ROLE-ADMINISTRATOR
    registered-at:  uint,   ;; Block height of registration
    proposals-made: uint,   ;; Total proposals submitted
    votes-cast:     uint,   ;; Total votes cast
    is-active:      bool    ;; Can be deactivated by an admin
  }
)

;; Governance proposals
(define-map proposals
  uint  ;; proposal-id
  {
    proposer:             principal,
    title:                (string-ascii 100),
    description:          (string-utf8 1000),
    category:             (string-ascii 50),   ;; e.g. "curriculum", "budget", "policy"
    created-at:           uint,
    voting-start:         uint,
    voting-end:           uint,
    status:               uint,
    votes-for:            uint,
    votes-against:        uint,
    votes-abstain:        uint,
    escrow-amount:        uint,                ;; microSTX locked in escrow
    escrow-funder:        (optional principal),
    escrow-released-at:   uint,                ;; Block height after which implementation is allowed
    implementation-notes: (string-utf8 500)   ;; Notes added when enacted
  }
)

;; Per-proposal vote records - prevents double voting
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote-type: uint, voted-at: uint }
)

;; Escrow balances held by this contract per proposal
(define-map escrow-balances
  uint  ;; proposal-id
  uint  ;; amount in microSTX
)

;; ============================================================
;; PRIVATE HELPER FUNCTIONS
;; ============================================================

;; Returns true if the address is an active registered member
(define-private (is-member (addr principal))
  (match (map-get? members addr)
    m (get is-active m)
    false
  )
)

;; Returns true if the address is an active administrator
(define-private (is-admin (addr principal))
  (match (map-get? members addr)
    m (and (get is-active m) (is-eq (get role m) ROLE-ADMINISTRATOR))
    false
  )
)

;; Returns true if addr is the contract deployer
(define-private (is-owner (addr principal))
  (is-eq addr CONTRACT-OWNER)
)

;; Safe integer percentage: (numerator / denominator) * 100
(define-private (calc-pct (numerator uint) (denominator uint))
  (if (is-eq denominator u0)
    u0
    (/ (* numerator u100) denominator)
  )
)

;; Returns true when the voting window for a proposal has closed
(define-private (voting-ended? (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (>= stacks-block-height (get voting-end p))
    false
  )
)

;; Returns true when the proposal is currently in its voting window
(define-private (voting-open? (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (and
        (is-eq (get status p) STATUS-ACTIVE)
        (>= stacks-block-height (get voting-start p))
        (< stacks-block-height (get voting-end p))
      )
    false
  )
)

;; Evaluates final vote outcome against quorum and approval thresholds
(define-private (passes-vote?
    (for-votes     uint)
    (against-votes uint)
    (abstain-votes uint)
    (total-members uint))
  (let (
    (total-votes      (+ for-votes (+ against-votes abstain-votes)))
    (quorum-met       (>= (calc-pct total-votes total-members) QUORUM-PERCENTAGE))
    (decisive-votes   (+ for-votes against-votes))
    (approval-met     (>= (calc-pct for-votes decisive-votes) APPROVAL-THRESHOLD))
  )
    (and quorum-met (> decisive-votes u0) approval-met)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - Member Management
;; ============================================================

;; Register yourself as a student or faculty member.
;; Anyone may self-register with ROLE-STUDENT or ROLE-FACULTY.
(define-public (register-member (role uint))
  (begin
    (asserts! (or (is-eq role ROLE-STUDENT) (is-eq role ROLE-FACULTY)) ERR-INVALID-ROLE)
    (asserts! (is-none (map-get? members tx-sender)) ERR-ALREADY-REGISTERED)
    (map-set members tx-sender {
      role:           role,
      registered-at:  stacks-block-height,
      proposals-made: u0,
      votes-cast:     u0,
      is-active:      true
    })
    (var-set member-count (+ (var-get member-count) u1))
    (ok true)
  )
)

;; Register a new administrator account.
;; Only the contract owner can grant administrator status.
(define-public (register-admin (addr principal))
  (begin
    (asserts! (is-owner tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? members addr)) ERR-ALREADY-REGISTERED)
    (map-set members addr {
      role:           ROLE-ADMINISTRATOR,
      registered-at:  stacks-block-height,
      proposals-made: u0,
      votes-cast:     u0,
      is-active:      true
    })
    (var-set member-count (+ (var-get member-count) u1))
    (ok true)
  )
)

;; Deactivate a member, revoking their ability to vote or submit proposals.
;; Only admins and the contract owner may deactivate members.
(define-public (deactivate-member (addr principal))
  (begin
    (asserts! (or (is-owner tx-sender) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (match (map-get? members addr)
      m  (begin
            (map-set members addr (merge m { is-active: false }))
            (ok true)
          )
      ERR-NOT-REGISTERED
    )
  )
)

;; Reactivate a previously deactivated member.
;; Only admins and the contract owner may reactivate members.
(define-public (reactivate-member (addr principal))
  (begin
    (asserts! (or (is-owner tx-sender) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (match (map-get? members addr)
      m  (begin
            (map-set members addr (merge m { is-active: true }))
            (ok true)
          )
      ERR-NOT-REGISTERED
    )
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - Proposal Lifecycle
;; ============================================================

;; Submit a new governance proposal.
;; Any active member may submit a proposal; it starts in PENDING status.
(define-public (submit-proposal
    (title       (string-ascii 100))
    (description (string-utf8 1000))
    (category    (string-ascii 50)))
  (let (
    (member      (unwrap! (map-get? members tx-sender) ERR-NOT-REGISTERED))
    (proposal-id (+ (var-get proposal-count) u1))
  )
    (asserts! (get is-active member) ERR-NOT-AUTHORIZED)
    (map-set proposals proposal-id {
      proposer:             tx-sender,
      title:                title,
      description:          description,
      category:             category,
      created-at:           stacks-block-height,
      voting-start:         u0,
      voting-end:           u0,
      status:               STATUS-PENDING,
      votes-for:            u0,
      votes-against:        u0,
      votes-abstain:        u0,
      escrow-amount:        u0,
      escrow-funder:        none,
      escrow-released-at:   u0,
      implementation-notes: u""
    })
    (map-set members tx-sender
      (merge member { proposals-made: (+ (get proposals-made member) u1) })
    )
    (var-set proposal-count proposal-id)
    (ok proposal-id)
  )
)

;; Activate a pending proposal to open the voting window.
;; The proposer, any admin, or the contract owner may activate.
(define-public (activate-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
  )
    (asserts! (is-eq (get status proposal) STATUS-PENDING) ERR-INVALID-STATUS)
    (asserts!
      (or
        (is-eq tx-sender (get proposer proposal))
        (is-admin tx-sender)
        (is-owner tx-sender)
      )
      ERR-NOT-AUTHORIZED
    )
    (map-set proposals proposal-id
      (merge proposal {
        status:       STATUS-ACTIVE,
        voting-start: stacks-block-height,
        voting-end:   (+ stacks-block-height VOTING-PERIOD-BLOCKS)
      })
    )
    (ok true)
  )
)

;; Cast a vote on an active proposal.
;; - A member cannot vote on their own proposal.
;; - Each member may vote only once per proposal.
;; - Accepted vote types: VOTE-FOR (u1), VOTE-AGAINST (u2), VOTE-ABSTAIN (u3).
(define-public (cast-vote (proposal-id uint) (vote-type uint))
  (let (
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    (member   (unwrap! (map-get? members tx-sender) ERR-NOT-REGISTERED))
    (vote-key { proposal-id: proposal-id, voter: tx-sender })
  )
    (asserts! (get is-active member) ERR-NOT-AUTHORIZED)
    (asserts! (voting-open? proposal-id) ERR-VOTING-CLOSED)
    (asserts! (is-none (map-get? votes vote-key)) ERR-ALREADY-VOTED)
    (asserts! (not (is-eq tx-sender (get proposer proposal))) ERR-SELF-VOTE)
    (asserts!
      (or
        (is-eq vote-type VOTE-FOR)
        (is-eq vote-type VOTE-AGAINST)
        (is-eq vote-type VOTE-ABSTAIN)
      )
      ERR-INVALID-VOTE-TYPE
    )
    ;; Record this member's vote
    (map-set votes vote-key { vote-type: vote-type, voted-at: stacks-block-height })
    ;; Update proposal vote tallies
    (map-set proposals proposal-id
      (if (is-eq vote-type VOTE-FOR)
        (merge proposal { votes-for:     (+ (get votes-for proposal) u1) })
        (if (is-eq vote-type VOTE-AGAINST)
          (merge proposal { votes-against: (+ (get votes-against proposal) u1) })
          (merge proposal { votes-abstain: (+ (get votes-abstain proposal) u1) })
        )
      )
    )
    ;; Increment the member's lifetime vote count
    (map-set members tx-sender
      (merge member { votes-cast: (+ (get votes-cast member) u1) })
    )
    (ok true)
  )
)

;; Finalize a proposal once its voting period has ended.
;; Determines APPROVED or REJECTED based on quorum and approval threshold.
;; Anyone may trigger finalization - it is a permissionless settlement step.
(define-public (finalize-proposal (proposal-id uint))
  (let (
    (proposal      (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    (total-members (var-get member-count))
  )
    (asserts! (is-eq (get status proposal) STATUS-ACTIVE) ERR-INVALID-STATUS)
    (asserts! (voting-ended? proposal-id) ERR-VOTING-ACTIVE)
    (let (
      (passed
        (passes-vote?
          (get votes-for      proposal)
          (get votes-against  proposal)
          (get votes-abstain  proposal)
          total-members
        )
      )
    )
      (map-set proposals proposal-id
        (merge proposal { status: (if passed STATUS-APPROVED STATUS-REJECTED) })
      )
      (ok passed)
    )
  )
)

;; Cancel a proposal before it is implemented.
;; The proposer, any admin, or the contract owner may cancel.
;; Any escrow funds are automatically refunded to the funder on cancellation.
(define-public (cancel-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    (escrowed (default-to u0 (map-get? escrow-balances proposal-id)))
  )
    (asserts!
      (or
        (is-eq tx-sender (get proposer proposal))
        (is-admin tx-sender)
        (is-owner tx-sender)
      )
      ERR-NOT-AUTHORIZED
    )
    (asserts!
      (or
        (is-eq (get status proposal) STATUS-PENDING)
        (is-eq (get status proposal) STATUS-ACTIVE)
        (is-eq (get status proposal) STATUS-APPROVED)
        (is-eq (get status proposal) STATUS-ESCROWED)
      )
      ERR-INVALID-STATUS
    )
    ;; Refund any escrowed STX to the original funder
    (and
      (> escrowed u0)
      (is-some (get escrow-funder proposal))
    )
    (if (and (> escrowed u0) (is-some (get escrow-funder proposal)))
      (let (
        (funder (unwrap! (get escrow-funder proposal) ERR-ESCROW-NOT-FUNDED))
      )
        (map-delete escrow-balances proposal-id)
        (try! (as-contract (stx-transfer? escrowed tx-sender funder)))
      )
      false
    )
    (map-set proposals proposal-id (merge proposal { status: STATUS-CANCELLED }))
    (ok true)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - Escrow & Implementation
;; ============================================================

;; Lock STX escrow to commit to implementing an approved proposal.
;; The escrow signals institutional commitment and starts the time-lock countdown.
;; Caller must be the proposer, an admin, or the contract owner.
(define-public (lock-escrow (proposal-id uint) (amount uint))
  (let (
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
  )
    (asserts! (is-eq (get status proposal) STATUS-APPROVED) ERR-INVALID-STATUS)
    (asserts! (>= amount MIN-ESCROW-AMOUNT) ERR-INVALID-AMOUNT)
    (asserts!
      (or
        (is-eq tx-sender (get proposer proposal))
        (is-admin tx-sender)
        (is-owner tx-sender)
      )
      ERR-NOT-AUTHORIZED
    )
    ;; Move funds into contract custody
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set escrow-balances proposal-id amount)
    (map-set proposals proposal-id
      (merge proposal {
        status:             STATUS-ESCROWED,
        escrow-amount:      amount,
        escrow-funder:      (some tx-sender),
        escrow-released-at: (+ stacks-block-height ESCROW-LOCK-BLOCKS)
      })
    )
    (ok true)
  )
)

;; Mark a proposal as implemented once the escrow time-lock has expired.
;; Returns the escrowed STX to the funder as a reward for fulfilling the commitment.
;; Only admins or the contract owner may call this function.
(define-public (implement-proposal (proposal-id uint) (notes (string-utf8 500)))
  (let (
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    (escrowed (default-to u0 (map-get? escrow-balances proposal-id)))
  )
    (asserts! (is-eq (get status proposal) STATUS-ESCROWED) ERR-INVALID-STATUS)
    (asserts! (>= stacks-block-height (get escrow-released-at proposal)) ERR-LOCK-PERIOD-ACTIVE)
    (asserts! (or (is-admin tx-sender) (is-owner tx-sender)) ERR-NOT-AUTHORIZED)
    ;; Release escrowed STX back to the funder upon successful enactment
    (if (and (> escrowed u0) (is-some (get escrow-funder proposal)))
      (let (
        (funder (unwrap! (get escrow-funder proposal) ERR-ESCROW-NOT-FUNDED))
      )
        (map-delete escrow-balances proposal-id)
        (try! (as-contract (stx-transfer? escrowed tx-sender funder)))
      )
      false
    )
    (map-set proposals proposal-id
      (merge proposal {
        status:               STATUS-IMPLEMENTED,
        implementation-notes: notes
      })
    )
    (ok true)
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

;; Retrieve full proposal details by ID
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Retrieve member profile for any address
(define-read-only (get-member (addr principal))
  (map-get? members addr)
)

;; Retrieve the vote record for a specific voter on a specific proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Returns true if the given voter has already cast a vote on this proposal
(define-read-only (has-voted (proposal-id uint) (voter principal))
  (is-some (map-get? votes { proposal-id: proposal-id, voter: voter }))
)

;; Total number of proposals ever submitted
(define-read-only (get-proposal-count)
  (var-get proposal-count)
)

;; Total number of registered members (including deactivated)
(define-read-only (get-member-count)
  (var-get member-count)
)

;; Current escrow balance held by this contract for a given proposal
(define-read-only (get-escrow-balance (proposal-id uint))
  (default-to u0 (map-get? escrow-balances proposal-id))
)

;; Summary of vote tallies for a proposal
(define-read-only (get-proposal-tally (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (some {
        votes-for:     (get votes-for p),
        votes-against: (get votes-against p),
        votes-abstain: (get votes-abstain p),
        total-votes:   (+ (get votes-for p) (+ (get votes-against p) (get votes-abstain p)))
      })
    none
  )
)

;; Returns the current status code of a proposal
(define-read-only (get-proposal-status (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (some (get status p))
    none
  )
)

;; Returns true if the proposal's voting window is currently open
(define-read-only (is-voting-open (proposal-id uint))
  (voting-open? proposal-id)
)

;; Returns the number of blocks remaining in the voting period (0 if closed)
(define-read-only (get-blocks-until-voting-ends (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (if (< stacks-block-height (get voting-end p))
        (- (get voting-end p) stacks-block-height)
        u0
      )
    u0
  )
)

;; Returns the number of blocks remaining in the escrow time-lock (0 if expired)
(define-read-only (get-blocks-until-escrow-release (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (if (< stacks-block-height (get escrow-released-at p))
        (- (get escrow-released-at p) stacks-block-height)
        u0
      )
    u0
  )
)

;; Returns the full set of on-chain governance parameters
(define-read-only (get-governance-params)
  {
    voting-period-blocks: VOTING-PERIOD-BLOCKS,
    escrow-lock-blocks:   ESCROW-LOCK-BLOCKS,
    quorum-percentage:    QUORUM-PERCENTAGE,
    approval-threshold:   APPROVAL-THRESHOLD,
    min-escrow-amount:    MIN-ESCROW-AMOUNT
  }
)

;; Checks whether a proposal would pass given current tallies and member count
(define-read-only (check-outcome (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (some (passes-vote?
              (get votes-for p)
              (get votes-against p)
              (get votes-abstain p)
              (var-get member-count)
            ))
    none
  )
)
