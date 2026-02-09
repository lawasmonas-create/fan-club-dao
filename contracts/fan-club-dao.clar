;; Fan Club DAO - Community Participation Rewards System
;; A decentralized autonomous organization for managing fan clubs with participation-based rewards

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-member (err u101))
(define-constant err-already-member (err u102))
(define-constant err-insufficient-stake (err u103))
(define-constant err-proposal-not-found (err u104))
(define-constant err-already-voted (err u105))
(define-constant err-voting-ended (err u106))
(define-constant err-voting-active (err u107))
(define-constant err-insufficient-points (err u108))
(define-constant err-insufficient-balance (err u109))
(define-constant err-invalid-activity (err u110))
(define-constant err-member-inactive (err u111))

;; Membership tier thresholds
(define-constant tier-bronze u0)
(define-constant tier-silver u100)
(define-constant tier-gold u500)
(define-constant tier-platinum u1000)

;; Activity point values
(define-constant points-content-creation u50)
(define-constant points-event-attendance u25)
(define-constant points-community-moderation u30)
(define-constant points-referral u40)
(define-constant points-voting u10)

;; Governance parameters
(define-constant min-proposal-points u100)
(define-constant voting-period-blocks u1008) ;; ~7 days
(define-constant quorum-percentage u10)

;; Membership stake requirement
(define-constant minimum-stake u1000000) ;; 1 STX in microSTX

;; Data Variables
(define-data-var total-members uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var proposal-counter uint u0)
(define-data-var activity-counter uint u0)

;; Data Maps

;; Member information storage
(define-map members
  principal
  {
    tier: (string-ascii 20),
    participation-points: uint,
    total-contributions: uint,
    join-block: uint,
    last-activity-block: uint,
    is-active: bool,
    rewards-claimed: uint
  }
)

;; Governance proposals
(define-map proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    yes-votes: uint,
    no-votes: uint,
    start-block: uint,
    end-block: uint,
    executed: bool,
    passed: bool
  }
)

;; Vote tracking
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote: bool, weight: uint }
)

;; Activity log
(define-map activities
  uint
  {
    member: principal,
    activity-type: (string-ascii 50),
    points-earned: uint,
    block-height: uint
  }
)

;; Private Functions

;; Calculate member tier based on participation points
(define-private (calculate-tier (points uint))
  (if (>= points tier-platinum)
    "platinum"
    (if (>= points tier-gold)
      "gold"
      (if (>= points tier-silver)
        "silver"
        "bronze"
      )
    )
  )
)

;; Calculate voting power based on tier
(define-private (get-tier-multiplier (tier (string-ascii 20)))
  (if (is-eq tier "platinum")
    u4
    (if (is-eq tier "gold")
      u3
      (if (is-eq tier "silver")
        u2
        u1
      )
    )
  )
)

;; Validate if member exists and is active
(define-private (validate-active-member (member principal))
  (match (map-get? members member)
    member-data (ok (get is-active member-data))
    err-not-member
  )
)

;; Calculate reward amount based on points and tier
(define-private (calculate-reward (points uint) (tier (string-ascii 20)))
  (let
    (
      (base-reward (* points u1000))
      (multiplier (get-tier-multiplier tier))
    )
    (* base-reward multiplier)
  )
)

;; Public Functions

;; Join the fan club as a new member
(define-public (join-fan-club)
  (let
    (
      (member tx-sender)
      (existing-member (map-get? members member))
    )
    (asserts! (is-none existing-member) err-already-member)
    (try! (stx-transfer? minimum-stake member (as-contract tx-sender)))
    (map-set members member
      {
        tier: "bronze",
        participation-points: u0,
        total-contributions: minimum-stake,
        join-block: stacks-block-height,
        last-activity-block: stacks-block-height,
        is-active: true,
        rewards-claimed: u0
      }
    )
    (var-set total-members (+ (var-get total-members) u1))
    (var-set treasury-balance (+ (var-get treasury-balance) minimum-stake))
    (ok true)
  )
)

;; Record member participation activity
(define-public (record-participation (activity-type (string-ascii 50)))
  (let
    (
      (member tx-sender)
      (member-data (unwrap! (map-get? members member) err-not-member))
      (points (if (is-eq activity-type "content-creation")
                points-content-creation
                (if (is-eq activity-type "event-attendance")
                  points-event-attendance
                  (if (is-eq activity-type "community-moderation")
                    points-community-moderation
                    (if (is-eq activity-type "referral")
                      points-referral
                      u0
                    )
                  )
                )
              ))
      (new-points (+ (get participation-points member-data) points))
      (new-tier (calculate-tier new-points))
      (activity-id (var-get activity-counter))
    )
    (asserts! (get is-active member-data) err-member-inactive)
    (asserts! (> points u0) err-invalid-activity)
    (map-set members member
      (merge member-data
        {
          participation-points: new-points,
          tier: new-tier,
          last-activity-block: stacks-block-height
        }
      )
    )
    (map-set activities activity-id
      {
        member: member,
        activity-type: activity-type,
        points-earned: points,
        block-height: stacks-block-height
      }
    )
    (var-set activity-counter (+ activity-id u1))
    (ok points)
  )
)

;; Create a governance proposal
(define-public (create-proposal (title (string-ascii 100)) (description (string-ascii 500)))
  (let
    (
      (proposer tx-sender)
      (member-data (unwrap! (map-get? members proposer) err-not-member))
      (proposal-id (var-get proposal-counter))
    )
    (asserts! (>= (get participation-points member-data) min-proposal-points) err-insufficient-points)
    (asserts! (get is-active member-data) err-member-inactive)
    (map-set proposals proposal-id
      {
        proposer: proposer,
        title: title,
        description: description,
        yes-votes: u0,
        no-votes: u0,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height voting-period-blocks),
        executed: false,
        passed: false
      }
    )
    (var-set proposal-counter (+ proposal-id u1))
    (ok proposal-id)
  )
)

;; Vote on an active proposal
(define-public (vote-on-proposal (proposal-id uint) (vote-yes bool))
  (let
    (
      (voter tx-sender)
      (member-data (unwrap! (map-get? members voter) err-not-member))
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
      (existing-vote (map-get? votes { proposal-id: proposal-id, voter: voter }))
      (vote-weight (* (get participation-points member-data) (get-tier-multiplier (get tier member-data))))
    )
    (asserts! (is-none existing-vote) err-already-voted)
    (asserts! (<= stacks-block-height (get end-block proposal)) err-voting-ended)
    (asserts! (get is-active member-data) err-member-inactive)
    (map-set votes
      { proposal-id: proposal-id, voter: voter }
      { vote: vote-yes, weight: vote-weight }
    )
    (if vote-yes
      (map-set proposals proposal-id
        (merge proposal { yes-votes: (+ (get yes-votes proposal) vote-weight) })
      )
      (map-set proposals proposal-id
        (merge proposal { no-votes: (+ (get no-votes proposal) vote-weight) })
      )
    )
    ;; Award voting participation points
    (map-set members voter
      (merge member-data
        {
          participation-points: (+ (get participation-points member-data) points-voting),
          last-activity-block: stacks-block-height
        }
      )
    )
    (ok true)
  )
)

;; Claim accumulated rewards
(define-public (claim-rewards)
  (let
    (
      (member tx-sender)
      (member-data (unwrap! (map-get? members member) err-not-member))
      (reward-amount (calculate-reward (get participation-points member-data) (get tier member-data)))
    )
    (asserts! (get is-active member-data) err-member-inactive)
    (asserts! (<= reward-amount (var-get treasury-balance)) err-insufficient-balance)
    (try! (as-contract (stx-transfer? reward-amount tx-sender member)))
    (map-set members member
      (merge member-data
        {
          rewards-claimed: (+ (get rewards-claimed member-data) reward-amount),
          participation-points: u0
        }
      )
    )
    (var-set treasury-balance (- (var-get treasury-balance) reward-amount))
    (ok reward-amount)
  )
)

;; Contribute additional funds to treasury
(define-public (contribute-to-treasury (amount uint))
  (let
    (
      (contributor tx-sender)
      (member-data (unwrap! (map-get? members contributor) err-not-member))
    )
    (asserts! (get is-active member-data) err-member-inactive)
    (try! (stx-transfer? amount contributor (as-contract tx-sender)))
    (map-set members contributor
      (merge member-data
        {
          total-contributions: (+ (get total-contributions member-data) amount)
        }
      )
    )
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok true)
  )
)

;; Execute a passed proposal
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
      (total-votes (+ (get yes-votes proposal) (get no-votes proposal)))
      (required-quorum (* (var-get total-members) quorum-percentage))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> stacks-block-height (get end-block proposal)) err-voting-active)
    (asserts! (not (get executed proposal)) err-voting-ended)
    (asserts! (>= total-votes required-quorum) err-insufficient-points)
    (let
      (
        (passed (> (get yes-votes proposal) (get no-votes proposal)))
      )
      (map-set proposals proposal-id
        (merge proposal { executed: true, passed: passed })
      )
      (ok passed)
    )
  )
)

;; Read-Only Functions

;; Get member information
(define-read-only (get-member-info (member principal))
  (ok (map-get? members member))
)

;; Get proposal details
(define-read-only (get-proposal-info (proposal-id uint))
  (ok (map-get? proposals proposal-id))
)

;; Get member's current tier
(define-read-only (get-member-tier (member principal))
  (match (map-get? members member)
    member-data (ok (get tier member-data))
    err-not-member
  )
)

;; Get treasury balance
(define-read-only (get-treasury-balance)
  (ok (var-get treasury-balance))
)

;; Get total member count
(define-read-only (get-total-members)
  (ok (var-get total-members))
)

;; Check if user is an active member
(define-read-only (is-member-active (member principal))
  (match (map-get? members member)
    member-data (ok (get is-active member-data))
    (ok false)
  )
)

;; Get member's voting power
(define-read-only (get-vote-power (member principal))
  (match (map-get? members member)
    member-data
      (ok (* (get participation-points member-data)
             (get-tier-multiplier (get tier member-data))))
    err-not-member
  )
)

;; Get activity log entry
(define-read-only (get-activity (activity-id uint))
  (ok (map-get? activities activity-id))
)

;; Get vote record
(define-read-only (get-vote-record (proposal-id uint) (voter principal))
  (ok (map-get? votes { proposal-id: proposal-id, voter: voter }))
)

;; Calculate potential reward without claiming
(define-read-only (get-pending-rewards (member principal))
  (match (map-get? members member)
    member-data
      (ok (calculate-reward (get participation-points member-data) (get tier member-data)))
    err-not-member
  )
)

;; title: fan-club-dao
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

