(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-invalid-proposal (err u104))
(define-constant err-voting-closed (err u105))
(define-constant err-already-voted (err u106))
(define-constant err-not-authorized (err u107))
(define-constant err-rental-expired (err u108))
(define-constant err-rental-active (err u109))
(define-constant err-not-renter (err u110))

(define-data-var next-satellite-id uint u1)
(define-data-var next-asteroid-id uint u1)
(define-data-var next-debris-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var governance-token-supply uint u1000000)
(define-data-var debris-reward-pool uint u10000)
(define-data-var next-rental-id uint u1)
(define-data-var rental-marketplace-fee uint u50)
(define-data-var next-auction-id uint u1)
(define-data-var next-subscription-id uint u1)
(define-data-var next-bounty-id uint u1)
(define-constant err-auction-not-found (err u111))
(define-constant err-bounty-not-found (err u112))

(define-map satellite-records
  uint
  {
    owner: principal,
    timestamp: uint,
    location: {lat: int, lng: int, altitude: uint},
    data-hash: (buff 32),
    verified: bool,
    verification-count: uint
  }
)

(define-map asteroid-claims
  uint
  {
    claimant: principal,
    location: {x: int, y: int, z: int},
    estimated-value: uint,
    status: (string-ascii 20),
    proposal-id: (optional uint),
    stake: uint
  }
)

(define-map debris-reports
  uint
  {
    reporter: principal,
    location: {x: int, y: int, z: int},
    size: uint,
    velocity: {vx: int, vy: int, vz: int},
    threat-level: uint,
    reward: uint,
    verified: bool
  }
)

(define-map governance-proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposal-type: (string-ascii 20),
    target-id: uint,
    votes-for: uint,
    votes-against: uint,
    voting-end: uint,
    executed: bool
  }
)

(define-map user-balances principal uint)
(define-map user-votes {proposal-id: uint, voter: principal} bool)
(define-map satellite-verifiers {satellite-id: uint, verifier: principal} bool)
(define-map authorized-satellites principal bool)

(define-map satellite-rentals
  uint
  {
    satellite-operator: principal,
    renter: (optional principal),
    hourly-rate: uint,
    start-block: uint,
    end-block: uint,
    total-cost: uint,
    status: (string-ascii 20),
    deposit: uint
  }
)

(define-map active-satellite-rentals principal uint)
(define-map data-access {user: principal, satellite-id: uint} bool)
(define-map satellite-auctions uint {satellite-id: uint, seller: principal, starting-price: uint, current-bid: uint, highest-bidder: (optional principal), end-block: uint, active: bool})
(define-map data-subscriptions
  uint
  {
    satellite-id: uint,
    subscriber: (optional principal),
    price-per-period: uint,
    period-blocks: uint,
    start-block: uint,
    end-block: uint,
    active: bool,
    auto-renew: bool
  }
)
(define-map user-subscriptions {user: principal, subscription-id: uint} bool)
(define-map debris-cleanup-bounties
  uint
  {
    poster: principal,
    debris-id: uint,
    bounty-amount: uint,
    claimed-by: (optional principal),
    completed: bool
  }
)

(define-read-only (get-satellite-record (satellite-id uint))
  (map-get? satellite-records satellite-id)
)

(define-read-only (get-asteroid-claim (asteroid-id uint))
  (map-get? asteroid-claims asteroid-id)
)

(define-read-only (get-debris-report (debris-id uint))
  (map-get? debris-reports debris-id)
)

(define-read-only (get-governance-proposal (proposal-id uint))
  (map-get? governance-proposals proposal-id)
)

(define-read-only (get-user-balance (user principal))
  (default-to u0 (map-get? user-balances user))
)

(define-read-only (has-voted (proposal-id uint) (voter principal))
  (default-to false (map-get? user-votes {proposal-id: proposal-id, voter: voter}))
)

(define-read-only (is-authorized-satellite (satellite principal))
  (default-to false (map-get? authorized-satellites satellite))
)

(define-read-only (get-satellite-rental (rental-id uint))
  (map-get? satellite-rentals rental-id)
)

(define-read-only (get-active-rental (satellite-operator principal))
  (map-get? active-satellite-rentals satellite-operator)
)

(define-read-only (get-satellite-auction (auction-id uint))
  (map-get? satellite-auctions auction-id)
)

(define-read-only (has-data-access (user principal) (satellite-id uint))
  (default-to false (map-get? data-access {user: user, satellite-id: satellite-id}))
)

(define-read-only (get-data-subscription (subscription-id uint))
  (map-get? data-subscriptions subscription-id)
)

(define-read-only (is-subscription-active (subscription-id uint))
  (match (map-get? data-subscriptions subscription-id)
    subscription (and
      (get active subscription)
      (>= stacks-block-height (get start-block subscription))
      (< stacks-block-height (get end-block subscription)))
    false)
)

(define-read-only (is-rental-active (rental-id uint))
  (match (map-get? satellite-rentals rental-id)
    rental (and 
      (>= stacks-block-height (get start-block rental))
      (< stacks-block-height (get end-block rental))
      (is-eq (get status rental) "active"))
    false)
)

(define-public (authorize-satellite (satellite principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-satellites satellite true))
  )
)

(define-public (submit-satellite-data 
  (lat int) (lng int) (altitude uint) (data-hash (buff 32)))
  (let ((satellite-id (var-get next-satellite-id)))
    (begin
      (asserts! (is-authorized-satellite tx-sender) err-not-authorized)
      (map-set satellite-records satellite-id
        {
          owner: tx-sender,
          timestamp: stacks-block-height,
          location: {lat: lat, lng: lng, altitude: altitude},
          data-hash: data-hash,
          verified: false,
          verification-count: u0
        }
      )
      (var-set next-satellite-id (+ satellite-id u1))
      (ok satellite-id)
    )
  )
)

(define-public (verify-satellite-data (satellite-id uint))
  (let ((record (unwrap! (map-get? satellite-records satellite-id) err-not-found))
        (verifier-key {satellite-id: satellite-id, verifier: tx-sender}))
    (begin
      (asserts! (not (default-to false (map-get? satellite-verifiers verifier-key))) err-already-exists)
      (asserts! (not (is-eq (get owner record) tx-sender)) err-not-authorized)
      (map-set satellite-verifiers verifier-key true)
      (map-set satellite-records satellite-id
        (merge record {
          verification-count: (+ (get verification-count record) u1),
          verified: (>= (+ (get verification-count record) u1) u3)
        })
      )
      (map-set user-balances tx-sender (+ (get-user-balance tx-sender) u10))
      (ok true)
    )
  )
)

(define-public (claim-asteroid 
  (x int) (y int) (z int) (estimated-value uint))
  (let ((asteroid-id (var-get next-asteroid-id))
        (required-stake (* estimated-value u10)))
    (begin
      (asserts! (>= (get-user-balance tx-sender) required-stake) err-insufficient-funds)
      (map-set user-balances tx-sender (- (get-user-balance tx-sender) required-stake))
      (map-set asteroid-claims asteroid-id
        {
          claimant: tx-sender,
          location: {x: x, y: y, z: z},
          estimated-value: estimated-value,
          status: "pending",
          proposal-id: none,
          stake: required-stake
        }
      )
      (var-set next-asteroid-id (+ asteroid-id u1))
      (ok asteroid-id)
    )
  )
)

(define-public (report-debris 
  (x int) (y int) (z int) (size uint) (vx int) (vy int) (vz int) (threat-level uint))
  (let ((debris-id (var-get next-debris-id))
        (reward (calculate-debris-reward threat-level size)))
    (begin
      (asserts! (<= threat-level u10) err-invalid-proposal)
      (map-set debris-reports debris-id
        {
          reporter: tx-sender,
          location: {x: x, y: y, z: z},
          size: size,
          velocity: {vx: vx, vy: vy, vz: vz},
          threat-level: threat-level,
          reward: reward,
          verified: false
        }
      )
      (var-set next-debris-id (+ debris-id u1))
      (ok debris-id)
    )
  )
)

(define-public (verify-debris-report (debris-id uint))
  (let ((report (unwrap! (map-get? debris-reports debris-id) err-not-found)))
    (begin
      (asserts! (not (is-eq (get reporter report) tx-sender)) err-not-authorized)
      (asserts! (not (get verified report)) err-already-exists)
      (map-set debris-reports debris-id (merge report {verified: true}))
      (map-set user-balances (get reporter report) 
        (+ (get-user-balance (get reporter report)) (get reward report)))
      (var-set debris-reward-pool (- (var-get debris-reward-pool) (get reward report)))
      (ok true)
    )
  )
)

(define-public (create-governance-proposal 
  (title (string-ascii 100)) (description (string-ascii 500)) 
  (proposal-type (string-ascii 20)) (target-id uint))
  (let ((proposal-id (var-get next-proposal-id))
        (voting-end (+ stacks-block-height u1440)))
    (begin
      (asserts! (>= (get-user-balance tx-sender) u100) err-insufficient-funds)
      (map-set governance-proposals proposal-id
        {
          proposer: tx-sender,
          title: title,
          description: description,
          proposal-type: proposal-type,
          target-id: target-id,
          votes-for: u0,
          votes-against: u0,
          voting-end: voting-end,
          executed: false
        }
      )
      (var-set next-proposal-id (+ proposal-id u1))
      (ok proposal-id)
    )
  )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let ((proposal (unwrap! (map-get? governance-proposals proposal-id) err-not-found))
        (voter-key {proposal-id: proposal-id, voter: tx-sender})
        (voting-power (get-user-balance tx-sender)))
    (begin
      (asserts! (< stacks-block-height (get voting-end proposal)) err-voting-closed)
      (asserts! (> voting-power u0) err-insufficient-funds)
      (asserts! (not (has-voted proposal-id tx-sender)) err-already-voted)
      (map-set user-votes voter-key true)
      (if vote-for
        (map-set governance-proposals proposal-id
          (merge proposal {votes-for: (+ (get votes-for proposal) voting-power)}))
        (map-set governance-proposals proposal-id
          (merge proposal {votes-against: (+ (get votes-against proposal) voting-power)}))
      )
      (ok true)
    )
  )
)

(define-public (execute-proposal (proposal-id uint))
  (let ((proposal (unwrap! (map-get? governance-proposals proposal-id) err-not-found)))
    (begin
      (asserts! (>= stacks-block-height (get voting-end proposal)) err-voting-closed)
      (asserts! (not (get executed proposal)) err-already-exists)
      (asserts! (> (get votes-for proposal) (get votes-against proposal)) err-invalid-proposal)
      (map-set governance-proposals proposal-id (merge proposal {executed: true}))
      (if (is-eq (get proposal-type proposal) "approve-claim")
        (approve-asteroid-claim (get target-id proposal))
        (ok true)
      )
    )
  )
)

(define-private (approve-asteroid-claim (asteroid-id uint))
  (let ((claim (unwrap! (map-get? asteroid-claims asteroid-id) err-not-found)))
    (begin
      (map-set asteroid-claims asteroid-id (merge claim {status: "approved"}))
      (ok true)
    )
  )
)

(define-private (calculate-debris-reward (threat-level uint) (size uint))
  (+ (* threat-level u10) (* size u5))
)

(define-public (mint-governance-tokens (recipient principal) (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount (var-get governance-token-supply)) err-insufficient-funds)
    (map-set user-balances recipient (+ (get-user-balance recipient) amount))
    (var-set governance-token-supply (- (var-get governance-token-supply) amount))
    (ok amount)
  )
)

(define-public (fund-debris-pool (amount uint))
  (begin
    (asserts! (>= (get-user-balance tx-sender) amount) err-insufficient-funds)
    (map-set user-balances tx-sender (- (get-user-balance tx-sender) amount))
    (var-set debris-reward-pool (+ (var-get debris-reward-pool) amount))
    (ok amount)
  )
)

(define-public (transfer-tokens (recipient principal) (amount uint))
  (begin
    (asserts! (>= (get-user-balance tx-sender) amount) err-insufficient-funds)
    (map-set user-balances tx-sender (- (get-user-balance tx-sender) amount))
    (map-set user-balances recipient (+ (get-user-balance recipient) amount))
    (ok amount)
  )
)

(define-public (create-satellite-rental (hourly-rate uint) (duration-hours uint))
  (let ((rental-id (var-get next-rental-id))
        (duration-blocks (* duration-hours u10))
        (required-deposit (* hourly-rate duration-hours u2)))
    (begin
      (asserts! (is-authorized-satellite tx-sender) err-not-authorized)
      (asserts! (is-none (map-get? active-satellite-rentals tx-sender)) err-rental-active)
      (asserts! (>= (get-user-balance tx-sender) required-deposit) err-insufficient-funds)
      (map-set user-balances tx-sender (- (get-user-balance tx-sender) required-deposit))
      (map-set satellite-rentals rental-id
        {
          satellite-operator: tx-sender,
          renter: none,
          hourly-rate: hourly-rate,
          start-block: u0,
          end-block: u0,
          total-cost: (* hourly-rate duration-hours),
          status: "available",
          deposit: required-deposit
        }
      )
      (map-set active-satellite-rentals tx-sender rental-id)
      (var-set next-rental-id (+ rental-id u1))
      (ok rental-id)
    )
  )
)

(define-public (rent-satellite (rental-id uint))
  (let ((rental (unwrap! (map-get? satellite-rentals rental-id) err-not-found))
        (total-payment (+ (get total-cost rental) (var-get rental-marketplace-fee))))
    (begin
      (asserts! (is-eq (get status rental) "available") err-rental-active)
      (asserts! (>= (get-user-balance tx-sender) total-payment) err-insufficient-funds)
      (asserts! (not (is-eq (get satellite-operator rental) tx-sender)) err-not-authorized)
      (map-set user-balances tx-sender (- (get-user-balance tx-sender) total-payment))
      (map-set satellite-rentals rental-id
        (merge rental {
          renter: (some tx-sender),
          start-block: stacks-block-height,
          end-block: (+ stacks-block-height (/ (get total-cost rental) (get hourly-rate rental)) u10),
          status: "active"
        })
      )
      (ok rental-id)
    )
  )
)

(define-public (end-satellite-rental (rental-id uint))
  (let ((rental (unwrap! (map-get? satellite-rentals rental-id) err-not-found)))
    (begin
      (asserts! (or (is-eq tx-sender (get satellite-operator rental)) 
                    (is-eq (some tx-sender) (get renter rental))) err-not-authorized)
      (asserts! (is-eq (get status rental) "active") err-not-found)
      (map-set satellite-rentals rental-id (merge rental {status: "completed"}))
      (map-delete active-satellite-rentals (get satellite-operator rental))
      (map-set user-balances (get satellite-operator rental)
        (+ (get-user-balance (get satellite-operator rental)) 
           (+ (get total-cost rental) (get deposit rental))))
      (ok true)
    )
  )
)

(define-public (cancel-satellite-rental (rental-id uint))
  (let ((rental (unwrap! (map-get? satellite-rentals rental-id) err-not-found)))
    (begin
      (asserts! (is-eq tx-sender (get satellite-operator rental)) err-not-authorized)
      (asserts! (is-eq (get status rental) "available") err-rental-active)
      (map-set satellite-rentals rental-id (merge rental {status: "cancelled"}))
      (map-delete active-satellite-rentals tx-sender)
      (map-set user-balances tx-sender (+ (get-user-balance tx-sender) (get deposit rental)))
      (ok true)
    )
  )
)

(define-public (submit-rental-satellite-data 
  (rental-id uint) (lat int) (lng int) (altitude uint) (data-hash (buff 32)))
  (let ((rental (unwrap! (map-get? satellite-rentals rental-id) err-not-found))
        (satellite-id (var-get next-satellite-id)))
    (begin
      (asserts! (is-eq (some tx-sender) (get renter rental)) err-not-renter)
      (asserts! (is-rental-active rental-id) err-rental-expired)
      (map-set satellite-records satellite-id
        {
          owner: tx-sender,
          timestamp: stacks-block-height,
          location: {lat: lat, lng: lng, altitude: altitude},
          data-hash: data-hash,
          verified: false,
          verification-count: u0
        }
      )
      (var-set next-satellite-id (+ satellite-id u1))
      (ok satellite-id)
    )
  )
)

(define-public (create-satellite-auction (satellite-id uint) (starting-price uint) (duration-blocks uint))
  (let ((record (unwrap! (map-get? satellite-records satellite-id) err-not-found))
        (auction-id (var-get next-auction-id))
        (end-block (+ stacks-block-height duration-blocks)))
    (begin
      (asserts! (is-eq tx-sender (get owner record)) err-not-authorized)
      (asserts! (get verified record) err-invalid-proposal)
      (asserts! (> starting-price u0) err-insufficient-funds)
      (map-set satellite-auctions auction-id
        {
          satellite-id: satellite-id,
          seller: tx-sender,
          starting-price: starting-price,
          current-bid: starting-price,
          highest-bidder: none,
          end-block: end-block,
          active: true
        }
      )
      (var-set next-auction-id (+ auction-id u1))
      (ok auction-id)
    )
  )
)

(define-public (place-bid (auction-id uint) (bid-amount uint))
  (let ((auction (unwrap! (map-get? satellite-auctions auction-id) err-auction-not-found))
        (previous-bidder (get highest-bidder auction)))
    (begin
      (asserts! (get active auction) err-voting-closed)
      (asserts! (< stacks-block-height (get end-block auction)) err-voting-closed)
      (asserts! (> bid-amount (get current-bid auction)) err-insufficient-funds)
      (asserts! (>= (get-user-balance tx-sender) bid-amount) err-insufficient-funds)
      (asserts! (not (is-eq (some tx-sender) previous-bidder)) err-already-voted)
      (if (is-some previous-bidder)
        (map-set user-balances (unwrap-panic previous-bidder) (+ (get-user-balance (unwrap-panic previous-bidder)) (get current-bid auction)))
        true
      )
      (map-set user-balances tx-sender (- (get-user-balance tx-sender) bid-amount))
      (map-set satellite-auctions auction-id
        (merge auction {
          current-bid: bid-amount,
          highest-bidder: (some tx-sender)
        })
      )
      (ok true)
    )
  )
)

(define-public (end-auction (auction-id uint))
  (let ((auction (unwrap! (map-get? satellite-auctions auction-id) err-auction-not-found))
        (winner (get highest-bidder auction)))
    (begin
      (asserts! (get active auction) err-already-exists)
      (asserts! (>= stacks-block-height (get end-block auction)) err-voting-closed)
      (map-set satellite-auctions auction-id (merge auction {active: false}))
      (if (is-some winner)
        (begin
          (map-set user-balances (get seller auction) (+ (get-user-balance (get seller auction)) (get current-bid auction)))
          (map-set data-access {user: (unwrap-panic winner), satellite-id: (get satellite-id auction)} true)
        )
        true
      )
      (ok true)
    )
  )
)

(define-public (create-data-subscription (satellite-id uint) (price-per-period uint) (period-blocks uint))
  (let ((subscription-id (var-get next-subscription-id)))
    (begin
      (asserts! (is-eq tx-sender contract-owner) err-owner-only)
      (map-set data-subscriptions subscription-id
        {
          satellite-id: satellite-id,
          subscriber: none,
          price-per-period: price-per-period,
          period-blocks: period-blocks,
          start-block: u0,
          end-block: u0,
          active: false,
          auto-renew: false
        }
      )
      (var-set next-subscription-id (+ subscription-id u1))
      (ok subscription-id)
    )
  )
)

(define-public (subscribe-to-data (subscription-id uint))
  (let ((subscription (unwrap! (map-get? data-subscriptions subscription-id) err-not-found))
        (cost (get price-per-period subscription)))
    (begin
      (asserts! (>= (get-user-balance tx-sender) cost) err-insufficient-funds)
      (asserts! (is-none (get subscriber subscription)) err-already-exists)
      (map-set user-balances tx-sender (- (get-user-balance tx-sender) cost))
      (map-set data-subscriptions subscription-id
        (merge subscription {
          subscriber: (some tx-sender),
          start-block: stacks-block-height,
          end-block: (+ stacks-block-height (get period-blocks subscription)),
          active: true,
          auto-renew: true
        })
      )
      (map-set user-subscriptions {user: tx-sender, subscription-id: subscription-id} true)
      (ok subscription-id)
    )
  )
)

(define-public (renew-subscription (subscription-id uint))
  (let ((subscription (unwrap! (map-get? data-subscriptions subscription-id) err-not-found))
        (cost (get price-per-period subscription)))
    (begin
      (asserts! (is-eq (some tx-sender) (get subscriber subscription)) err-not-authorized)
      (asserts! (>= (get-user-balance tx-sender) cost) err-insufficient-funds)
      (map-set user-balances tx-sender (- (get-user-balance tx-sender) cost))
      (map-set data-subscriptions subscription-id
        (merge subscription {
          end-block: (+ (get end-block subscription) (get period-blocks subscription))
        })
      )
      (ok subscription-id)
    )
  )
)

(define-public (cancel-subscription (subscription-id uint))
  (let ((subscription (unwrap! (map-get? data-subscriptions subscription-id) err-not-found)))
    (begin
      (asserts! (is-eq (some tx-sender) (get subscriber subscription)) err-not-authorized)
      (map-set data-subscriptions subscription-id
        (merge subscription {
          active: false,
          auto-renew: false
        })
      )
      (map-delete user-subscriptions {user: tx-sender, subscription-id: subscription-id})
      (ok subscription-id)
    )
  )
)

(define-public (create-debris-cleanup-bounty (debris-id uint) (bounty-amount uint))
  (let ((bounty-id (var-get next-bounty-id)))
    (begin
      (asserts! (>= (get-user-balance tx-sender) bounty-amount) err-insufficient-funds)
      (asserts! (is-some (map-get? debris-reports debris-id)) err-not-found)
      (map-set user-balances tx-sender (- (get-user-balance tx-sender) bounty-amount))
      (map-set debris-cleanup-bounties bounty-id
        {
          poster: tx-sender,
          debris-id: debris-id,
          bounty-amount: bounty-amount,
          claimed-by: none,
          completed: false
        }
      )
      (var-set next-bounty-id (+ bounty-id u1))
      (ok bounty-id)
    )
  )
)

(define-public (claim-debris-cleanup-bounty (bounty-id uint))
  (let ((bounty (unwrap! (map-get? debris-cleanup-bounties bounty-id) err-bounty-not-found)))
    (begin
      (asserts! (is-none (get claimed-by bounty)) err-already-exists)
      (map-set debris-cleanup-bounties bounty-id
        (merge bounty {claimed-by: (some tx-sender)})
      )
      (ok bounty-id)
    )
  )
)

(define-public (complete-debris-cleanup-bounty (bounty-id uint))
  (let ((bounty (unwrap! (map-get? debris-cleanup-bounties bounty-id) err-bounty-not-found)))
    (begin
      (asserts! (is-eq (some tx-sender) (get claimed-by bounty)) err-not-authorized)
      (asserts! (not (get completed bounty)) err-already-exists)
      (map-set debris-cleanup-bounties bounty-id (merge bounty {completed: true}))
      (map-set user-balances tx-sender (+ (get-user-balance tx-sender) (get bounty-amount bounty)))
      (ok bounty-id)
    )
  )
)

(define-read-only (get-contract-stats)
  {
    total-satellites: (- (var-get next-satellite-id) u1),
    total-claims: (- (var-get next-asteroid-id) u1),
    total-debris-reports: (- (var-get next-debris-id) u1),
    total-proposals: (- (var-get next-proposal-id) u1),
    remaining-token-supply: (var-get governance-token-supply),
    debris-reward-pool: (var-get debris-reward-pool),
    total-rentals: (- (var-get next-rental-id) u1),
    rental-marketplace-fee: (var-get rental-marketplace-fee),
    total-auctions: (- (var-get next-auction-id) u1),
    total-subscriptions: (- (var-get next-subscription-id) u1),
    total-bounties: (- (var-get next-bounty-id) u1)
  }
)

(define-read-only (get-debris-cleanup-bounty (bounty-id uint))
  (map-get? debris-cleanup-bounties bounty-id)
)
