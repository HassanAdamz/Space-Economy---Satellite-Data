(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-invalid-proposal (err u104))
(define-constant err-voting-closed (err u105))
(define-constant err-already-voted (err u106))
(define-constant err-not-authorized (err u107))

(define-data-var next-satellite-id uint u1)
(define-data-var next-asteroid-id uint u1)
(define-data-var next-debris-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var governance-token-supply uint u1000000)
(define-data-var debris-reward-pool uint u10000)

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

(define-read-only (get-contract-stats)
  {
    total-satellites: (- (var-get next-satellite-id) u1),
    total-claims: (- (var-get next-asteroid-id) u1),
    total-debris-reports: (- (var-get next-debris-id) u1),
    total-proposals: (- (var-get next-proposal-id) u1),
    remaining-token-supply: (var-get governance-token-supply),
    debris-reward-pool: (var-get debris-reward-pool)
  }
)
