# AcademicGov

Institutional policy governance with community participation and escrow-locked implementation for academic decision-making.

AcademicGov is a decentralized governance system built on the Stacks blockchain for academic institutions. It enables community-driven policy proposals, democratic voting with enforced quorum requirements, and escrow-secured implementation commitments. The contract encodes the full lifecycle of a governance decision — from proposal submission through democratic vote, approval, escrow commitment, and final enactment — entirely on-chain in Clarity.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
  - [Member Management](#member-management)
  - [Proposal Lifecycle](#proposal-lifecycle)
  - [Escrow and Implementation](#escrow-and-implementation)
  - [Read-Only Queries](#read-only-queries)
- [Proposal Lifecycle Overview](#proposal-lifecycle-overview)
- [Governance Parameters](#governance-parameters)
- [Error Reference](#error-reference)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

- **Role-based membership** — Three distinct roles (Student, Faculty, Administrator) with differentiated registration permissions and participation rights.
- **Self-registration for community members** — Students and faculty can join the governance system independently; administrator accounts are granted exclusively by the contract owner.
- **Structured proposal submission** — Any active member may submit titled, categorized proposals with a full description field supporting Unicode content.
- **Time-bounded democratic voting** — Each activated proposal enters a fixed voting window (~10 days on Stacks mainnet). Votes can be cast as For, Against, or Abstain.
- **Quorum enforcement** — A proposal must reach a minimum 30% participation rate across all registered members for its outcome to be valid.
- **Supermajority approval threshold** — Among decisive votes (For and Against), at least 60% must be For votes for a proposal to be approved.
- **Anti-self-vote protection** — Proposers are prohibited from voting on their own submissions.
- **Escrow-secured implementation commitment** — Approved proposals require a minimum 1 STX escrow deposit to enter the implementation phase, providing a concrete financial signal of institutional commitment.
- **Mandatory time-lock before enactment** — After escrow is funded, a ~2-day lock period gives the community time to review before the proposal can be marked as implemented.
- **Automatic escrow refund** — Upon successful implementation, the escrowed STX is returned to the funder. On cancellation, any escrow is also fully refunded.
- **Permissionless finalization** — Anyone can call the finalize function after a voting period ends, preventing governance from being stalled by inaction.
- **Full on-chain auditability** — Vote records, proposal history, member activity counters, and governance parameters are all stored and queryable on-chain.
- **Member activation controls** — Administrators can deactivate and reactivate members, providing a mechanism to manage participation integrity without removing historical records.

---

## Technical Specifications

| Property              | Value                                                          |
|-----------------------|----------------------------------------------------------------|
| Blockchain            | Stacks                                                         |
| Smart Contract Language | Clarity 3                                                    |
| Development Framework | Clarinet                                                       |
| Test Framework        | Vitest with Clarinet JS SDK                                    |
| Contract File         | `AcademicGov_contract/contracts/AcademicGov.clar`             |
| Voting Period         | 1,440 blocks (~10 days at ~10 min/block)                       |
| Escrow Lock Period    | 288 blocks (~2 days at ~10 min/block)                          |
| Quorum Requirement    | 30% of total registered members must participate              |
| Approval Threshold    | 60% of decisive (For + Against) votes must be For             |
| Minimum Escrow        | 1,000,000 microSTX (1 STX)                                     |
| Member Roles          | Student (0), Faculty (1), Administrator (2)                   |
| Proposal Statuses     | Pending, Active, Approved, Rejected, Escrowed, Implemented, Cancelled |
| Vote Types            | For (1), Against (2), Abstain (3)                             |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.x or later
- [Node.js](https://nodejs.org/) v18 or later (for running tests)
- [npm](https://www.npmjs.com/) or [yarn](https://yarnpkg.com/)

### Setup

1. Clone the repository:

```bash
git clone <repository-url>
cd AcademicGov
```

2. Navigate to the contract project directory:

```bash
cd AcademicGov_contract
```

3. Install test dependencies:

```bash
npm install
```

4. Verify the contract compiles without errors:

```bash
clarinet check
```

5. Run the test suite:

```bash
npm test
```

---

## Usage Examples

The examples below use the Clarinet console. Run `clarinet console` from within the `AcademicGov_contract` directory to start an interactive session.

### Register as a Faculty Member

```clarity
;; Role 0 = Student, Role 1 = Faculty
(contract-call? .AcademicGov register-member u1)
```

### Register an Administrator (Contract Owner Only)

```clarity
(contract-call? .AcademicGov register-admin 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)
```

### Submit a Governance Proposal

```clarity
(contract-call? .AcademicGov submit-proposal
  "Revised Remote Learning Policy"
  u"Proposal to formalize hybrid attendance requirements and update the grading rubric for asynchronous participation across all undergraduate programs."
  "policy")
```

### Activate a Proposal to Open Voting

```clarity
;; proposal-id is returned by submit-proposal (starts at u1)
(contract-call? .AcademicGov activate-proposal u1)
```

### Cast a Vote

```clarity
;; Vote types: u1 = For, u2 = Against, u3 = Abstain
(contract-call? .AcademicGov cast-vote u1 u1)
```

### Finalize a Proposal After Voting Ends

```clarity
;; Can be called by anyone once the voting window has closed
(contract-call? .AcademicGov finalize-proposal u1)
```

### Lock Escrow to Commit to Implementation

```clarity
;; Deposit 2 STX (2,000,000 microSTX) for an approved proposal
(contract-call? .AcademicGov lock-escrow u1 u2000000)
```

### Mark a Proposal as Implemented

```clarity
;; Only callable by admins or contract owner after escrow lock period expires
(contract-call? .AcademicGov implement-proposal u1
  u"Remote learning policy ratified. Updated handbook distributed to all departments on block 150000.")
```

### Query Proposal Details

```clarity
(contract-call? .AcademicGov get-proposal u1)
```

### Check Current Vote Tally

```clarity
(contract-call? .AcademicGov get-proposal-tally u1)
```

### Check Governance Parameters

```clarity
(contract-call? .AcademicGov get-governance-params)
```

---

## Contract Functions

### Member Management

#### `register-member`

```clarity
(define-public (register-member (role uint)) (response bool uint))
```

Self-registers the transaction sender as a community member. Accepts role `u0` (Student) or `u1` (Faculty). Each address may only register once. Increments the global member count, which factors into quorum calculations.

- **Access:** Any unregistered principal
- **Parameters:** `role` — `u0` for Student, `u1` for Faculty
- **Errors:** `ERR-INVALID-ROLE` (u111) if role is not 0 or 1; `ERR-ALREADY-REGISTERED` (u101) if already registered

---

#### `register-admin`

```clarity
(define-public (register-admin (addr principal)) (response bool uint))
```

Registers the specified address as an Administrator. Administrators hold elevated governance privileges, including the ability to activate and cancel proposals and deactivate members. Only the contract deployer can call this function.

- **Access:** Contract owner only
- **Parameters:** `addr` — the principal to register as Administrator
- **Errors:** `ERR-NOT-AUTHORIZED` (u100); `ERR-ALREADY-REGISTERED` (u101)

---

#### `deactivate-member`

```clarity
(define-public (deactivate-member (addr principal)) (response bool uint))
```

Sets the target member's `is-active` flag to `false`, preventing them from submitting proposals or casting votes. Historical data (proposals submitted, votes cast) is preserved.

- **Access:** Contract owner or any active Administrator
- **Parameters:** `addr` — the member to deactivate
- **Errors:** `ERR-NOT-AUTHORIZED` (u100); `ERR-NOT-REGISTERED` (u102)

---

#### `reactivate-member`

```clarity
(define-public (reactivate-member (addr principal)) (response bool uint))
```

Restores an inactive member's participation rights by setting `is-active` back to `true`.

- **Access:** Contract owner or any active Administrator
- **Parameters:** `addr` — the member to reactivate
- **Errors:** `ERR-NOT-AUTHORIZED` (u100); `ERR-NOT-REGISTERED` (u102)

---

### Proposal Lifecycle

#### `submit-proposal`

```clarity
(define-public (submit-proposal
    (title       (string-ascii 100))
    (description (string-utf8 1000))
    (category    (string-ascii 50)))
  (response uint uint))
```

Creates a new governance proposal in `PENDING` status. Returns the assigned proposal ID (auto-incremented from 1). The proposer's `proposals-made` counter is incremented. The proposal does not enter voting until `activate-proposal` is called.

- **Access:** Any active registered member
- **Parameters:**
  - `title` — ASCII string up to 100 characters
  - `description` — UTF-8 string up to 1,000 characters
  - `category` — ASCII string up to 50 characters (e.g., `"curriculum"`, `"budget"`, `"policy"`)
- **Returns:** `(ok proposal-id)` on success
- **Errors:** `ERR-NOT-REGISTERED` (u102); `ERR-NOT-AUTHORIZED` (u100) if member is inactive

---

#### `activate-proposal`

```clarity
(define-public (activate-proposal (proposal-id uint)) (response bool uint))
```

Transitions a `PENDING` proposal to `ACTIVE`, setting `voting-start` to the current block height and `voting-end` to `voting-start + 1440` blocks. Only the proposer, any Administrator, or the contract owner may activate a proposal.

- **Access:** Proposer, any active Administrator, or contract owner
- **Parameters:** `proposal-id` — the ID of the proposal to activate
- **Errors:** `ERR-PROPOSAL-NOT-FOUND` (u103); `ERR-INVALID-STATUS` (u104); `ERR-NOT-AUTHORIZED` (u100)

---

#### `cast-vote`

```clarity
(define-public (cast-vote (proposal-id uint) (vote-type uint)) (response bool uint))
```

Records a vote on an active proposal. Each member may vote exactly once per proposal. Proposers may not vote on their own submissions. The vote tally on the proposal is updated atomically and the member's `votes-cast` counter is incremented.

- **Access:** Any active registered member (except the proposer of that specific proposal)
- **Parameters:**
  - `proposal-id` — the ID of the target proposal
  - `vote-type` — `u1` (For), `u2` (Against), or `u3` (Abstain)
- **Errors:** `ERR-NOT-REGISTERED` (u102); `ERR-NOT-AUTHORIZED` (u100) if inactive; `ERR-VOTING-CLOSED` (u106) if outside voting window; `ERR-ALREADY-VOTED` (u105); `ERR-SELF-VOTE` (u112); `ERR-INVALID-VOTE-TYPE` (u110)

---

#### `finalize-proposal`

```clarity
(define-public (finalize-proposal (proposal-id uint)) (response bool uint))
```

Evaluates the final vote outcome once the voting period has ended. Sets the proposal status to `APPROVED` or `REJECTED` based on whether quorum was met (30% of members) and the approval threshold was reached (60% of For+Against). Returns `(ok true)` if the proposal passed, `(ok false)` if rejected. This function is permissionless — any account can trigger finalization.

- **Access:** Any principal
- **Parameters:** `proposal-id` — the ID of the proposal to finalize
- **Errors:** `ERR-PROPOSAL-NOT-FOUND` (u103); `ERR-INVALID-STATUS` (u104) if not `ACTIVE`; `ERR-VOTING-ACTIVE` (u107) if voting period has not yet ended

---

#### `cancel-proposal`

```clarity
(define-public (cancel-proposal (proposal-id uint)) (response bool uint))
```

Cancels a proposal that is in `PENDING`, `ACTIVE`, `APPROVED`, or `ESCROWED` status. If escrow funds have been deposited, they are automatically transferred back to the original funder before the status is set to `CANCELLED`.

- **Access:** Proposer, any active Administrator, or contract owner
- **Parameters:** `proposal-id` — the ID of the proposal to cancel
- **Errors:** `ERR-PROPOSAL-NOT-FOUND` (u103); `ERR-NOT-AUTHORIZED` (u100); `ERR-INVALID-STATUS` (u104) if already `REJECTED`, `IMPLEMENTED`, or `CANCELLED`

---

### Escrow and Implementation

#### `lock-escrow`

```clarity
(define-public (lock-escrow (proposal-id uint) (amount uint)) (response bool uint))
```

Transfers STX from the caller into the contract as an escrow commitment for an approved proposal. The minimum deposit is 1,000,000 microSTX (1 STX). After the transfer, the proposal advances to `ESCROWED` status and a time-lock is set, expiring 288 blocks after the current block. The implementation step cannot proceed until this lock expires.

- **Access:** Proposer, any active Administrator, or contract owner
- **Parameters:**
  - `proposal-id` — the ID of the approved proposal
  - `amount` — microSTX to deposit (minimum 1,000,000)
- **Errors:** `ERR-PROPOSAL-NOT-FOUND` (u103); `ERR-INVALID-STATUS` (u104) if not `APPROVED`; `ERR-INVALID-AMOUNT` (u113) if below minimum; `ERR-NOT-AUTHORIZED` (u100)

---

#### `implement-proposal`

```clarity
(define-public (implement-proposal
    (proposal-id uint)
    (notes       (string-utf8 500)))
  (response bool uint))
```

Marks an escrowed proposal as fully implemented once the time-lock has expired. The escrowed STX is returned to the original funder. Implementation notes (up to 500 UTF-8 characters) are stored permanently on-chain alongside the proposal record.

- **Access:** Any active Administrator or contract owner
- **Parameters:**
  - `proposal-id` — the ID of the escrowed proposal
  - `notes` — UTF-8 string describing implementation actions taken
- **Errors:** `ERR-PROPOSAL-NOT-FOUND` (u103); `ERR-INVALID-STATUS` (u104) if not `ESCROWED`; `ERR-LOCK-PERIOD-ACTIVE` (u109) if time-lock has not expired; `ERR-NOT-AUTHORIZED` (u100)

---

### Read-Only Queries

#### `get-proposal`

```clarity
(define-read-only (get-proposal (proposal-id uint))
  (optional { ... }))
```

Returns the complete proposal record for a given ID, or `none` if not found. The record includes proposer, title, description, category, timing data, status, vote tallies, escrow details, and implementation notes.

---

#### `get-member`

```clarity
(define-read-only (get-member (addr principal))
  (optional { role: uint, registered-at: uint, proposals-made: uint, votes-cast: uint, is-active: bool }))
```

Returns the membership record for the specified address, or `none` if not registered.

---

#### `get-vote`

```clarity
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (optional { vote-type: uint, voted-at: uint }))
```

Returns the vote record for a specific voter on a specific proposal, including the vote type and the block height at which it was cast.

---

#### `has-voted`

```clarity
(define-read-only (has-voted (proposal-id uint) (voter principal)) bool)
```

Returns `true` if the specified principal has already cast a vote on the given proposal.

---

#### `get-proposal-count`

```clarity
(define-read-only (get-proposal-count) uint)
```

Returns the total number of proposals ever submitted (the current proposal ID counter).

---

#### `get-member-count`

```clarity
(define-read-only (get-member-count) uint)
```

Returns the total number of registered members, including deactivated ones. This value is used as the denominator in quorum calculations.

---

#### `get-escrow-balance`

```clarity
(define-read-only (get-escrow-balance (proposal-id uint)) uint)
```

Returns the amount of microSTX currently held in escrow for the specified proposal. Returns `u0` if no escrow exists.

---

#### `get-proposal-tally`

```clarity
(define-read-only (get-proposal-tally (proposal-id uint))
  (optional { votes-for: uint, votes-against: uint, votes-abstain: uint, total-votes: uint }))
```

Returns an aggregated vote summary for the proposal, including individual counts and the combined total.

---

#### `get-proposal-status`

```clarity
(define-read-only (get-proposal-status (proposal-id uint)) (optional uint))
```

Returns the current numeric status code of the proposal. See the [Proposal Lifecycle Overview](#proposal-lifecycle-overview) for status code definitions.

---

#### `is-voting-open`

```clarity
(define-read-only (is-voting-open (proposal-id uint)) bool)
```

Returns `true` if the proposal is in `ACTIVE` status and the current block height falls within the voting window.

---

#### `get-blocks-until-voting-ends`

```clarity
(define-read-only (get-blocks-until-voting-ends (proposal-id uint)) uint)
```

Returns the number of blocks remaining before the voting period closes. Returns `u0` if the voting window has already passed.

---

#### `get-blocks-until-escrow-release`

```clarity
(define-read-only (get-blocks-until-escrow-release (proposal-id uint)) uint)
```

Returns the number of blocks remaining in the escrow time-lock. Returns `u0` if the lock has expired or no escrow exists.

---

#### `get-governance-params`

```clarity
(define-read-only (get-governance-params)
  { voting-period-blocks: uint, escrow-lock-blocks: uint, quorum-percentage: uint, approval-threshold: uint, min-escrow-amount: uint })
```

Returns all fixed governance constants defined in the contract: voting period, escrow lock duration, quorum percentage, approval threshold, and the minimum escrow deposit amount.

---

#### `check-outcome`

```clarity
(define-read-only (check-outcome (proposal-id uint)) (optional bool))
```

Simulates the vote outcome for a proposal based on its current tallies and the current total member count. Returns `(some true)` if the proposal would pass, `(some false)` if it would fail, or `none` if the proposal does not exist. Useful for monitoring a live vote before finalization.

---

## Proposal Lifecycle Overview

```
  submit-proposal
        |
        v
    [PENDING] --------cancel-proposal--------> [CANCELLED]
        |
  activate-proposal
        |
        v
    [ACTIVE] ---------cancel-proposal--------> [CANCELLED]
        |
  finalize-proposal (after voting-end)
        |
   +----+----+
   |         |
[APPROVED] [REJECTED]
   |
   |----------cancel-proposal----------------> [CANCELLED]
   |
  lock-escrow (>= 1 STX)
   |
   v
 [ESCROWED] --------cancel-proposal---------> [CANCELLED]
   |
  implement-proposal (after escrow-released-at)
   |
   v
[IMPLEMENTED]
```

| Status Code | Name        | Description                                          |
|-------------|-------------|------------------------------------------------------|
| u0          | PENDING     | Submitted but voting has not been opened             |
| u1          | ACTIVE      | Voting window is open                                |
| u2          | APPROVED    | Passed vote thresholds; awaiting escrow              |
| u3          | REJECTED    | Failed to meet quorum or approval threshold          |
| u4          | ESCROWED    | Escrow deposited; within time-lock window            |
| u5          | IMPLEMENTED | Successfully enacted on-chain                       |
| u6          | CANCELLED   | Withdrawn by proposer, admin, or contract owner      |

---

## Governance Parameters

All parameters are defined as compile-time constants in the contract and apply uniformly to every proposal.

| Parameter             | Value         | Approximate Real-World Duration        |
|-----------------------|---------------|----------------------------------------|
| Voting period         | 1,440 blocks  | ~10 days (at ~10 min/block on Stacks)  |
| Escrow lock period    | 288 blocks    | ~2 days (at ~10 min/block on Stacks)   |
| Quorum requirement    | 30%           | 30% of all registered members must vote|
| Approval threshold    | 60%           | 60% of For+Against votes must be For   |
| Minimum escrow amount | 1,000,000 uSTX| 1 STX                                  |

**Quorum calculation:** `(total-votes / member-count) * 100 >= 30`

**Approval calculation:** `(for-votes / (for-votes + against-votes)) * 100 >= 60`

Abstain votes count toward quorum (participation) but are excluded from the approval ratio calculation.

---

## Error Reference

| Error Constant          | Code | Cause                                                              |
|-------------------------|------|--------------------------------------------------------------------|
| `ERR-NOT-AUTHORIZED`    | u100 | Caller lacks permission for this operation                         |
| `ERR-ALREADY-REGISTERED`| u101 | The address is already in the member registry                      |
| `ERR-NOT-REGISTERED`    | u102 | The address has no membership record                               |
| `ERR-PROPOSAL-NOT-FOUND`| u103 | No proposal exists with the given ID                               |
| `ERR-INVALID-STATUS`    | u104 | The proposal is not in the required status for this operation      |
| `ERR-ALREADY-VOTED`     | u105 | The caller has already cast a vote on this proposal                |
| `ERR-VOTING-CLOSED`     | u106 | The voting window for this proposal is not currently open          |
| `ERR-VOTING-ACTIVE`     | u107 | The voting period has not yet ended; cannot finalize               |
| `ERR-ESCROW-NOT-FUNDED` | u108 | Escrow funder record is missing when a refund is attempted         |
| `ERR-LOCK-PERIOD-ACTIVE`| u109 | The escrow time-lock has not yet expired                           |
| `ERR-INVALID-VOTE-TYPE` | u110 | Vote type is not u1, u2, or u3                                     |
| `ERR-INVALID-ROLE`      | u111 | Role is not u0 (Student) or u1 (Faculty) for self-registration     |
| `ERR-SELF-VOTE`         | u112 | Proposers may not vote on their own proposals                      |
| `ERR-INVALID-AMOUNT`    | u113 | Escrow amount is below the 1 STX minimum                           |

---

## Deployment Guide

### Local Development (Devnet)

1. Start a local Clarinet devnet environment:

```bash
cd AcademicGov_contract
clarinet devnet start
```

This launches a local Bitcoin node, Stacks node, and API server using Docker. The deployer account is pre-funded with test STX.

2. The contract is automatically deployed from `Clarinet.toml` configuration. The deployer address on devnet is:

```
ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
```

3. Interact with the contract via the Clarinet console:

```bash
clarinet console
```

### Testnet Deployment

1. Configure your deployer account in `settings/Testnet.toml`. Replace the mnemonic with your own funded testnet wallet.

2. Deploy using the Clarinet deployment command:

```bash
clarinet deployments apply --testnet
```

3. Confirm the transaction on the Stacks testnet explorer at `https://explorer.hiro.so/?chain=testnet`.

### Mainnet Deployment

1. Ensure the deployer wallet in `settings/Mainnet.toml` holds sufficient STX to cover deployment fees.

2. Review and audit the contract thoroughly before mainnet deployment.

3. Deploy with:

```bash
clarinet deployments apply --mainnet
```

4. After deployment, the first operational step is to call `register-admin` to designate one or more Administrator accounts. Until at least one administrator is registered, governance relies entirely on the contract owner for proposal activation and implementation.

### Post-Deployment Initialization

After deployment, follow this initialization sequence:

```clarity
;; Step 1: Register initial administrators
(contract-call? .AcademicGov register-admin 'SP_ADMIN_ADDRESS_1)
(contract-call? .AcademicGov register-admin 'SP_ADMIN_ADDRESS_2)

;; Step 2: Community members self-register
;; (called by individual members from their own wallets)
(contract-call? .AcademicGov register-member u0)  ;; student
(contract-call? .AcademicGov register-member u1)  ;; faculty
```

---

## Security Notes

### Access Control

- The contract owner (deployer address) is set permanently at deployment as a `define-constant`. There is no ownership transfer mechanism, so the deploying wallet must be secured appropriately.
- Administrator status is the only elevated role that can be granted post-deployment. Limit the number of administrator accounts and secure their keys accordingly.
- Deactivating a member does not remove their proposals or vote records. All on-chain history is permanent.

### Escrow Custody

- Escrowed STX is held in the contract account (`as-contract`) between the `lock-escrow` and `implement-proposal` (or `cancel-proposal`) calls.
- The refund recipient is recorded at the time `lock-escrow` is called and cannot be changed afterward. Verify the funder address before initiating escrow.
- On cancellation, the refund is sent directly to the recorded escrow funder regardless of who calls `cancel-proposal`.

### Voting Integrity

- The `votes` map uses a composite key of `{ proposal-id, voter }` to enforce one vote per address per proposal. This is enforced at the map level and cannot be circumvented.
- Proposers are blocked from voting on their own submissions via an explicit identity check (`ERR-SELF-VOTE`).
- The member count used for quorum calculation is a cumulative counter that includes deactivated members. Institutions should consider this when deactivating members, as a high number of deactivated accounts may make quorum harder to reach.

### Permissionless Finalization

- The `finalize-proposal` function can be called by any address, including non-members, after the voting window closes. This is intentional to prevent governance gridlock, but means a third party can trigger outcome settlement. The outcome is deterministic based solely on on-chain vote data.

### Block-Time Assumptions

- Governance time windows (voting period, escrow lock) are expressed in Stacks blocks. The approximate real-world durations assume ~10 minutes per block. Actual block times may vary, affecting how long these windows last in practice.

### Integer Arithmetic

- The quorum and approval percentage calculations use integer arithmetic (`/ (* numerator 100) denominator`). This truncates fractional remainders, which means a result of, for example, 59.99% will be treated as 59% and fail the threshold check. This is standard for Clarity contracts and is consistent across all calculations.

### No Upgradeability

- AcademicGov is a non-upgradeable Clarity contract. Once deployed, the governance parameters, role definitions, and business logic are immutable. Any changes would require deploying a new contract. Plan governance parameters carefully before mainnet deployment.
