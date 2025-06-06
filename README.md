# 📝 Petitia - Immutable Petition Protocol

> 🔒 Create and sign petitions on the blockchain with permanent, tamper-proof records

## 🌟 Overview

Petitia is a decentralized petition platform built on Stacks blockchain using Clarity smart contracts. It enables users to create petitions, collect signatures, and maintain an immutable record of all petition activities.

## ✨ Features

- 📋 **Create Petitions**: Launch petitions with title, description, target signatures, and deadline
- ✍️ **Sign Petitions**: Add your signature with optional comments
- 🔐 **Immutable Records**: All signatures are permanently stored on-chain
- ⏰ **Time-bound**: Petitions have configurable deadlines
- 📊 **Progress Tracking**: Monitor signature count and success status
- 🚫 **Duplicate Prevention**: Users can only sign each petition once

## 🚀 Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Stacks wallet for testing

### Installation

```bash
git clone <your-repo>
cd petitia
clarinet check
```

## 📖 Usage

### Creating a Petition

```clarity
(contract-call? .Petitia create-petition 
  "Save the Local Park" 
  "We petition the city council to preserve our community park from development" 
  u100 
  u1000)
```

### Signing a Petition

```clarity
(contract-call? .Petitia sign-petition 
  u1 
  (some "I strongly support this cause!"))
```

### Checking Petition Status

```clarity
(contract-call? .Petitia get-petition u1)
(contract-call? .Petitia get-petition-status u1)
(contract-call? .Petitia get-petition-progress u1)
```

## 🔧 Contract Functions

### Public Functions

| Function | Description |
|----------|-------------|
| `create-petition` | 📝 Create a new petition |
| `sign-petition` | ✍️ Sign an existing petition |
| `close-petition` | 🔒 Close petition (creator only) |

### Read-Only Functions

| Function | Description |
|----------|-------------|
| `get-petition` | 📋 Get petition details |
| `get-signature` | ✍️ Get signature details |
| `has-signed` | ❓ Check if user signed |
| `get-petition-signers` | 👥 Get all signers |
| `is-petition-successful` | 🎯 Check if target reached |
| `get-petition-status` | 📊 Get current status |

## 🧪 Testing

```bash
clarinet test
```

## 📊 Data Structure

### Petition Object
```clarity
{
  creator: principal,
  title: string-ascii,
  description: string-ascii,
  target-signatures: uint,
  current-signatures: uint,
  created-at: uint,
  deadline: uint,
  is-active: bool
}
```

## 🛡️ Security Features

- ✅ Duplicate signature prevention
- ✅ Creator-only petition closure
- ✅ Deadline enforcement
- ✅ Input validation
- ✅ Immutable signature records

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch
3. Commit your changes
4. Push to the branch
5. Create a Pull Request

## 📄 License

MIT License - feel free to use this code for your own projects!

## 🔗 Links

- [Stacks Documentation](https://docs.stacks.co/)
- [Clarity Language Reference](https://docs.stacks.co/clarity/)
- [Clarinet Documentation](https://github.com/hirosystems/clarinet)



