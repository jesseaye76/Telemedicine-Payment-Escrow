# 🏥 Telemedicine Payment Escrow

A secure smart contract for telemedicine consultations where funds are held in escrow and released after doctor confirmation.

## 🚀 Features

- 💰 **Secure Escrow**: Patient funds held safely until consultation completion
- ✅ **Doctor Confirmation**: Doctors must confirm consultation before payment release
- ⏰ **Automatic Timeout**: Built-in refund mechanism after 144 blocks (~24 hours)
- 🔄 **Flexible Cancellation**: Early cancellation within 10 blocks
- 🚨 **Emergency Controls**: Contract owner can handle disputes
- 💸 **Withdrawal System**: Doctors can withdraw earned funds anytime

## 📋 Contract Functions

### For Patients

#### `create-consultation`
```clarity
(create-consultation doctor-principal amount)
```
Creates a new consultation and deposits STX into escrow.
- Returns: Consultation ID
- Example: `(create-consultation 'SP1234...ABCD u1000000)` (1 STX)

#### `cancel-consultation`
```clarity
(cancel-consultation consultation-id)
```
Cancel consultation within first 10 blocks for full refund.

#### `refund-consultation`
```clarity
(refund-consultation consultation-id)
```
Get refund after timeout period (144 blocks).

### For Doctors

#### `confirm-consultation`
```clarity
(confirm-consultation consultation-id)
```
Confirm completed consultation to release payment.

#### `withdraw-earnings`
```clarity
(withdraw-earnings)
```
Withdraw all accumulated earnings from confirmed consultations.

### Read-Only Functions

#### `get-consultation`
```clarity
(get-consultation consultation-id)
```
Get consultation details by ID.

#### `get-doctor-balance`
```clarity
(get-doctor-balance doctor-principal)
```
Check doctor's withdrawable balance.

#### `is-consultation-expired`
```clarity
(is-consultation-expired consultation-id)
```
Check if consultation has passed timeout period.

## 🔧 Usage Example

1. **Patient books consultation:**
   ```clarity
   (create-consultation 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 u5000000)
   ;; Returns consultation ID: u1
   ```

2. **Doctor completes consultation:**
   ```clarity
   (confirm-consultation u1)
   ;; Funds moved to doctor's balance
   ```

3. **Doctor withdraws earnings:**
   ```clarity
   (withdraw-earnings)
   ;; STX transferred to doctor's wallet
   ```

## 🛡️ Error Codes

| Code | Description |
|------|-------------|
| `u400` | Invalid amount |
| `u401` | Not authorized |
| `u402` | Insufficient funds |
| `u404` | Consultation not found |
| `u409` | Consultation already completed |
| `u410` | Consultation expired |
| `u411` | Already confirmed |
| `u412` | Timeout not reached |

## ⚙️ Configuration

- **Timeout Period**: 144 blocks (~24 hours)
- **Early Cancel Window**: 10 blocks (~100 minutes)
- **Minimum Amount**: 1 microSTX

## 📊 Consultation States

- `"pending"` - Awaiting doctor confirmation
- `"completed"` - Confirmed by doctor
- `"cancelled"` - Cancelled by patient (early)
- `"refunded"` - Refunded after timeout
- `"emergency-refunded"` - Emergency refund by contract owner

## 🧪 Testing

Run the test suite:
```bash
clarinet test
```

## 🏗️ Development

1. Install [Clarinet](https://github.com/hirosystems/clarinet)
2. Clone this repository
3. Run `clarinet check` to validate contract
4. Deploy with `clarinet deploy`

## 📜 License

MIT License - feel free to use for your telemedicine platform!

---
*Built with ❤️ for secure healthcare payments*
