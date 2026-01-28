# Magento Setup Automator

The **Magento Setup Automator** makes setting up a Magento project fast, consistent, and painless. Simply enter the required details when prompted, and the script takes care of the rest.

## Why Is This Needed?
If you’ve worked with Magento before, you’ll know how painful it can be to get everything configured correctly, especially Apache (`httpd`), PHP, and all their dependencies.

This tool automates the entire process to:
- Ensure consistency across environments
    
- Reduce setup time dramatically
    
- Simplify demos and training
    
- Help teams and clients focus on development, not configuration
   
## What Does It Do?

The automator performs the following tasks:

1. Check/install Homebrew
    
2. Check/install Apache (`httpd`)
    
3. Check/install PHP
    
4. Check/install Composer
    
5. Increase PHP memory limits
    
6. Enable required Apache modules:
    
    - `deflate_module`
        
    - `rewrite_module`
        
    - `vhost_alias_module`
        
7. Enable Apache virtual hosts
    
8. Enable PHP execution in Apache
    
9. Change Apache port number
    
10. Configure directory index and PHP file handling
    
11. Check/install MySQL
    
12. Create a database
    
13. Install a new or existing Magento project
    
14. Install OpenSearch / Elasticsearch
    
15. Add localhost entries to the hosts file
    
16. Run Magento installation
    

It also handles smaller tasks behind the scenes, such as stopping and starting services when needed.

## Quick Start

```bash
git clone <repository-url>
cd <repository-directory>
bash magento-setup.sh
```

Follow the prompts and choose the setup option that fits your use case.

## Setup Options

### 1. Install the Latest Version of Magento

As of **27/01/2025**, the latest supported Magento version is:

- **Magento:** `2.4.8`
    
- **PHP:** `8.4`
    
- **MySQL:** `8.0`
    
- **Elasticsearch:** Deprecated
    
- **OpenSearch:** `3.4`
    
When prompted, enter the required versions and the script will handle the full setup for you.


### 2. Set Up an Existing Codebase

Use this option when working with an existing Magento project. Follow the same versioning used by your team or as defined in the project’s `composer.json`.

#### Prerequisites

Before running the script:

- MySQL must already be installed and running
    
- A database must be created
    
- A database dump must be imported
    
- An `auth.json` file must exist for Composer authentication  
    (required to install licensed Magento packages)
    

When the script prompts for the database name, ensure it matches the prepared database.

## Supported Devices

-  macOS (primary support)
    
-  Linux (partial support, not guaranteed)
    
-  Windows (not supported)
    

## Upcoming Enhancements

- Linux and Windows support
    
- Database setup from SQL dumps
    
- Ability to install specific Magento versions

## Screenshots
![Script running on a fresh VM](https://github.com/user-attachments/assets/e188123e-34a9-4b2d-943d-c8dbc63fc4d1)

<p align="center">
  <em>Script running on a fresh VM</em>
</p>


    
