# Digital Asset Ownership Registry Smart Contract

## Overview

The Digital Asset Ownership Registry is a decentralized smart contract built on the Stacks blockchain that provides verifiable proof of creation and ownership for intellectual property. The system leverages cryptographic hashing and blockchain timestamping to establish immutable records of digital asset ownership, supporting transfers, licensing, and metadata management.

## Core Features

### Asset Registration
- Register digital assets using cryptographic hash fingerprints
- Automatic assignment of unique asset identifiers
- Timestamped proof of creation at block height
- Metadata URI storage for external asset information
- Configurable registration fees collected by the contract

### Ownership Management
- Transfer ownership to different principals
- Query current and original owners
- Verify ownership status before operations
- Protection against unauthorized transfers

### Licensing System
- Grant usage licenses to third parties
- Support for multiple license types
- Optional expiration dates based on block height
- Revocation capabilities for asset owners and administrators
- Validate active license status

### Hash Verification
- Prevent duplicate registrations of identical content
- Verify content integrity by comparing hashes
- Lookup assets by their cryptographic fingerprint
- 32-byte hash requirement (SHA-256 compatible)

### Administrative Controls
- Modify registration fees (capped at 1,000,000,000 microSTX)
- Transfer administrator privileges
- Override asset activation status
- Revoke licenses when necessary

## Technical Specifications

### Storage Maps

**digital-assets**
- Key: asset-identifier (uint)
- Values: original-creator, current-owner, registration-height, cryptographic-hash, metadata-location, active-status

**content-hash-index**
- Key: cryptographic-hash (buff 32)
- Value: asset-identifier (uint)

**usage-licenses**
- Key: asset-identifier (uint), license-holder (principal)
- Values: permission-type, grant-height, expiration-height, license-terms, revocation-status

### Error Codes

- ERR-UNAUTHORIZED-ACCESS (u1000): Caller lacks required permissions
- ERR-INVALID-HASH-LENGTH (u1001): Hash must be exactly 32 bytes
- ERR-EMPTY-HASH-VALUE (u1002): Hash cannot be all zeros
- ERR-DUPLICATE-HASH-ENTRY (u1003): Hash already registered
- ERR-RECORD-NOT-FOUND (u1004): Asset ID does not exist
- ERR-INVALID-ASSET-ID (u1005): Invalid asset identifier format
- ERR-NOT-ADMIN (u1007): Administrative privileges required
- ERR-REVOKED-REGISTRATION (u1008): Asset has been deactivated
- ERR-INVALID-ADDRESS (u1012): Principal address is invalid
- ERR-EMPTY-METADATA (u1014): Metadata string cannot be empty
- ERR-LICENSE-NOT-FOUND (u1016): No license exists for holder
- ERR-LICENSE-EXPIRED (u1017): License validity period has ended
- ERR-LICENSE-ALREADY-EXISTS (u1018): Valid license already exists

## Public Functions

### Registration

**create-asset-registration**
```clarity
(create-asset-registration (content-hash (buff 32)) (metadata-uri (string-utf8 256)))
```
Registers a new digital asset with the provided hash and metadata URI. Returns the assigned asset identifier. Requires payment of registration fee if configured.

**process-batch-registration**
```clarity
(process-batch-registration 
  (first-hash (buff 32)) (first-metadata (string-utf8 256))
  (second-hash (optional (buff 32))) (second-metadata (optional (string-utf8 256)))
  (third-hash (optional (buff 32))) (third-metadata (optional (string-utf8 256))))
```
Registers up to three assets in a single transaction. Returns list of assigned identifiers.

### Ownership

**execute-ownership-transfer**
```clarity
(execute-ownership-transfer (identifier uint) (new-owner principal))
```
Transfers asset ownership to a new principal. Only callable by current owner for active assets.

**modify-asset-metadata**
```clarity
(modify-asset-metadata (identifier uint) (updated-metadata (string-utf8 256)))
```
Updates the metadata URI for an asset. Only callable by current owner for active assets.

**update-activation-status**
```clarity
(update-activation-status (identifier uint) (activation-flag bool))
```
Activates or deactivates an asset. Callable by owner or administrator.

### Licensing

**issue-usage-license**
```clarity
(issue-usage-license 
  (identifier uint) 
  (holder-address principal) 
  (permission-type (string-utf8 64))
  (expiration-block (optional uint))
  (license-terms (string-utf8 256)))
```
Grants a usage license to a principal. Only callable by current owner. Cannot issue duplicate active licenses.

**cancel-usage-license**
```clarity
(cancel-usage-license (identifier uint) (holder-address principal))
```
Revokes an active license. Callable by owner or administrator.

### Administration

**update-administrator**
```clarity
(update-administrator (new-administrator principal))
```
Transfers administrative privileges. Only callable by current administrator.

**modify-registration-fee**
```clarity
(modify-registration-fee (updated-fee uint))
```
Changes the registration fee for new assets. Only callable by administrator. Maximum fee is 1,000,000,000 microSTX.

## Read-Only Functions

**query-registration-fee**
Returns the current registration fee in microSTX.

**query-administrator**
Returns the current administrator principal.

**query-asset-owner**
Returns the current owner of an asset.

**query-asset-creator**
Returns the original creator of an asset.

**query-complete-asset-data**
Returns all stored information for an asset.

**verify-content-hash**
Compares a provided hash against the registered hash for an asset.

**check-hash-registration**
Returns whether a hash has been registered.

**lookup-asset-by-hash**
Returns the asset identifier associated with a hash.

**check-asset-status**
Returns whether an asset is currently active.

**query-total-registered-assets**
Returns the total number of registered assets.

**query-license-information**
Returns complete license details for a holder.

**verify-license-validity**
Returns whether a principal holds a valid active license.

**query-total-issued-licenses**
Returns the total number of licenses issued.

## Usage Examples

### Register an Asset
```clarity
(contract-call? .asset-registry create-asset-registration 
  0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef
  u"ipfs://QmExample...")
```

### Transfer Ownership
```clarity
(contract-call? .asset-registry execute-ownership-transfer 
  u1 
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### Issue a License
```clarity
(contract-call? .asset-registry issue-usage-license
  u1
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
  u"commercial-use"
  (some u1000000)
  u"Terms and conditions apply")
```

### Verify Ownership
```clarity
(contract-call? .asset-registry query-asset-owner u1)
```

## Security Considerations

- All hash values must be exactly 32 bytes to prevent malformed entries
- Duplicate hashes are rejected to ensure uniqueness
- Only asset owners can transfer ownership or modify metadata
- Administrators have limited override capabilities for status and license revocation
- Registration fees are transferred to the contract address
- Empty or zero addresses are rejected
- Expired licenses are automatically considered invalid

## Events

The contract emits blockchain events for key operations:
- ip-registered: New asset registration
- ownership-transferred: Ownership changes
- metadata-updated: Metadata modifications
- status-changed: Activation status changes
- license-granted: New license issuance
- license-revoked: License cancellation