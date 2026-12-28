# Mikrotik - OpenTofu

[![Thumbnail](docs/img/thumbnail.png)](docs/img/thumbnail.png)

This repository contains [OpenTofu](https://opentofu.org/) automation for my entire Mikrotik-powered home network, applied and orchestrated via [Terragrunt](https://terragrunt.gruntwork.io/).

The purpose of this repository is to provide a structured and repeatable way to manage and automate the setup of my MikroTik devices using Infrastructure as Code (IaC) principles.

## 🤔 Why OpenTofu for Network Infrastructure?

Fundamentally speaking, there is nothing that sets this approach apart from, say, a configuration script or just backing up and importing the configuration on the device. Yet, I still decided to use OpenTofu for this. Why?

1. **I'm weird like that** 🤓

   As someone who works in DevOps as my main gig, manual configurations (or ClickOps, as we also call it 😉), makes me cringe and I avoid it like the plague. I like defining configuration as code whenever possible since it makes it easy to reproduce and tweak this system.

2. **Skill ~~Issue~~Development** 💪🏻

   Working on this project provides a practical, hands-on opportunity to explore advanced OpenTofu and Terragrunt features and patterns. Not to mention that breaking something takes my entire internet away until I fix it, and fixing it without internet may be tricker than you think. This forces me to think more carefully about the configuration before applying.

3. **Because I can** 🤷🏼

   Not everything in life has to have a good reason. Sometimes reinventing the wheel just to learn or doing things for the heck of it are valid reasons.

## 🌐 Network Overview

[![Network Diagram](docs/img/network-diagram.drawio.png)](docs/img/network-diagram.drawio.png)

This project provides automated deployment and management for the following devices in my infrastructure:

- **RB5009 router** -> main router + firewall + CAPSMAN server
- **cAP AX Access Point** -> provisioned via CAPSMAN
- **CRS310 switch** -> Rack Switch
- **Hex switch** -> Living Room Switch (no AP functionality used here)

I was initially planning to also add some more details about my network, like VLAN setup and wireless networks and whatnot, but then I realised I can't really be bothered to also update those whenever I change something, so if you're curious, feel free to look at the code!

## 📁 Project Structure

```bash
├── .github/                # Various repo configuration/metadata files
│   └── workflows/          # GitHub workflows (linting only)
├── docs/img                # Network Diagram(s)
├── infrastructure/         # Terragrunt configurations
│   ├── 1password/          # 1Password secret injection
│   │   ├── kubernetes-utils-mikrotik/ # Logins the utils cluster reads
│   │   ├── kubernetes-home-ops-mikrotik/ # Logins the home cluster reads
│   │   ├── mikrotik-users/ # RouterOS user credentials
│   │   └── mikrotik-wireguard-keys/ # WireGuard key pairs
│   ├── cloudflare/         # Cloudflare DNS records
│   │   ├── primary/        # Primary zone (mirceanton.com)
│   │   └── secondary/      # Secondary zone
│   └── mikrotik/           # MikroTik device configurations
│       ├── globals.hcl     # Shared global variables (VLANs, DNS, users, etc.)
│       ├── device.hcl      # Provider and base module inputs shared by every device
│       ├── network.hcl     # Every VLAN, host and address, in one place
│       ├── router-rb5009/  # Router: router module, one file of values per area (DHCP, firewall, etc.)
│       │   ├── flows.hcl   # What may enter and leave each VLAN
│       │   └── firewall.hcl # Guards no flow can override, admin access and NAT
│       ├── switch-crs310/  # Rack switch: base module + port map
│       ├── switch-hex/     # Living room switch: base module + port map
│       └── ap-capxl/       # Access point: base module + port map
├── modules/                # RouterOS modules
│   ├── base/               # What every device gets: system, users, bridge, VLANs, ports
│   └── router/             # base + DHCP, DNS, firewall, WAN, WiFi and WireGuard
├── CONTEXT.md              # What the words used in this repo mean
├── root.hcl               # Root Terragrunt configuration (remote state)
└── README.md              # This file, lol
```

Each device is one unit with one state. To remove something from a device, delete it from the config and apply: OpenTofu destroys whatever is no longer there. Deleting a whole unit is different, as nothing runs against its state anymore, so run `terragrunt destroy` in it first.

> The RouterOS modules live in [`modules`](modules).
> The other OpenTofu modules are in dedicated repositories:
> [`terraform-modules-1password`](https://github.com/mirceanton/terraform-modules-1password),
> [`terraform-modules-cloudflare`](https://github.com/mirceanton/terraform-modules-cloudflare)

## 🚀 Getting Started

### ⚙️ Requirements

- [OpenTofu](https://opentofu.org/) - Infrastructure as Code tool (`terraform` also works)
- [Terragrunt](https://terragrunt.gruntwork.io/) - OpenTofu/Terraform orchestrator
- [1pass cli](https://developer.1password.com/docs/cli/) - for injecting secrets into 1Password vaults
- [mise](https://mise.jdx.dev/) for managing dependencies
- Access to a [BackBlaze](https://www.backblaze.com/) B2 bucket for remote state storage or any other S3 compatible service

### 🔧 Initial Device Setup

Before applying any OpenTofu configurations, new Mikrotik devices need some minimal setup. I will not go into details here, but I did write a [blog post](https://mirceanton.com/posts/mikrotik-terraform-getting-started/) about onboarding a Mikrotik device under Terraform.

### 🌍 Environment Setup

This project uses environment variables for sensitive configuration. Set up the following environment variables:

```bash
# MikroTik device credentials
export MIKROTIK_USERNAME="your_username"
export MIKROTIK_PASSWORD="your_password"

# ISP credentials (for PPPoE)
export PPPOE_USERNAME="your_pppoe_username"
export PPPOE_PASSWORD="your_pppoe_password"

# WiFi passphrases
export WIFI_PASSPHRASE_HOME_5GHZ="your_passphrase"
export WIFI_PASSPHRASE_HOME_2GHZ="your_passphrase"
export WIFI_PASSPHRASE_GUEST="your_passphrase"

# For injecting secrets into 1Password vaults
export OP_SERVICE_ACCOUNT_TOKEN="onepassword token here"
```

### ☁️ Remote State Configuration

This project uses BackBlaze B2 for remote state storage. The state configuration is defined in `root.hcl` and automatically manages state files for each device configuration.

To authenticate against the B2 API endpoint, you need these environment variables configured:

```bash
export AWS_ACCESS_KEY_ID="your_b2_key_id"
export AWS_SECRET_ACCESS_KEY="your_b2_application_key"
```

Previously, I was using local state files with [SOPS](https://github.com/getsops/sops) encryption to manage sensitive data in the state. While this approach worked, I ultimately decided to migrate to remote state storage to simplify the workflow by removing the encryption/decryption step, and also to stop polluting my commit history with redundant `chore: terraform apply` commits.
This may prove to be problematic if I end up cutting my own internet access during an `apply`... but he who lives by the sword, he also dies by it 🗿

## 🤖 CI/CD

[gruntled](https://github.com/mirceanton/gruntled) runs Terragrunt from the utils cluster. It plans pull requests, applies `main` and checks for drift. On GitHub it only shows change counts, a risk level and a link: full plans and errors stay in its [private UI](https://gruntled.admin.mirceanton.com/mikrotik-terraform).

It is deployed from [`admin-ops`](https://github.com/mirceanton/admin-ops/tree/main/apps/gruntled). Its secrets there have to match [`.env.1pass`](.env.1pass), so change both together.

GitHub Actions only lints. To plan by hand, load the variables from `.env.1pass` and run `terragrunt run --all -- plan`.

## ⚠️ Limitations

While this project aims to provide comprehensive automation for Mikrotik devices, there are some limitations:

- Initial setup still requires manual configuration before OpenTofu can be applied
- Complex configurations sometimes require a multi-step approach rather than a single `apply`
- The risk of cutting yourself off of the internet may be low... but it's never zero. Ask me how I know! 😉
- Prepare to get close and intimate with `tofu state mv` if you plan to rename or move objects around. Very few things are stateless, so they can't be deleted and recreated generally.

## 🤝 Sharing & Risks

By publishing this repository, I accept the risk of exposing aspects of my home network topology. While I've taken **some** steps to ensure sensitive information is managed securely, sharing this code inherently comes with certain risks.

All that being said, I ultimately decided to open-source this code and publish it for 2 main reasons:

1. I believe that sharing knowledge is valuable to the community. As I have learned from others, so shall others be able to learn from me. Such is the cycle.
2. I truly believe this was an interesting project. I hope that seeing this will inspire others to attempt similar projects and in turn also share their experiences.

## 📺 Learn More

If you want to dive deeper into this project, check out these resources:

### YouTube Videos

| Video | Description |
|-------|-------------|
| [![Initial Presentation](https://img.youtube.com/vi/86LRoxuU5kg/0.jpg)](https://youtu.be/86LRoxuU5kg) | **[Terraform Automation for MikroTik](https://youtu.be/86LRoxuU5kg)** - Initial presentation covering the project overview and Terraform-based automation approach |
| [![Terragrunt Migration](https://img.youtube.com/vi/WHzgvH2zgdo/0.jpg)](https://youtu.be/WHzgvH2zgdo) | **[Migration to Terragrunt](https://youtu.be/WHzgvH2zgdo)** - Deep dive into migrating the project to Terragrunt for better structure and DRY configurations |

### Blog Posts

- 📝 [Getting Started With MikroTik and Terraform](https://mirceanton.com/posts/mikrotik-terraform-getting-started/) - A comprehensive guide on onboarding a brand-new MikroTik device under Terraform management, including connecting Terraform to MikroTik, importing the default configuration, and making initial modifications.

## ⚖️ License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
