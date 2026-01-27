# -----------------------------
# Colors (bold)
# -----------------------------
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
RED='\033[1;31m'
RESET='\033[0m'

# -----------------------------
# Utility functions
# -----------------------------
validate_php_version() {
    local version="$1"
    if ! brew search php@ | grep -q "php@${version}"; then
        printf "%b\n" "${RED}PHP version ${version} is not available in Homebrew${RESET}"
        printf "%b\n" "${YELLOW}Available PHP versions:${RESET}"
        brew search php@ | grep -E "php@[0-9]+\.[0-9]+" | head -5
        return 1
    fi
    return 0
}

check_service_status() {
    local service="$1"
    if brew services list | grep -q "${service}.*started"; then
        return 0
    else
        return 1
    fi
}

# -----------------------------
# Ensure Homebrew is in PATH
# -----------------------------
if [ -x /opt/homebrew/bin/brew ]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
elif [ -x /usr/local/bin/brew ]; then
    eval "$(/usr/local/bin/brew shellenv)"
fi

# -----------------------------
# Check/install Homebrew
# -----------------------------
printf "%b\n" "${GREEN}Checking Homebrew...${RESET}"
if ! command -v brew >/dev/null 2>&1; then
    printf "%b\n" "${GREEN}Homebrew not found. Installing...${RESET}"
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    eval "$(/opt/homebrew/bin/brew shellenv)"
else
    printf "%b\n" "${GREEN}Homebrew is already installed.${RESET}"
fi

# -----------------------------
# Stop any running Apache
# -----------------------------
printf "%b\n" "${GREEN}Stopping built-in Apache server...${RESET}"
sudo apachectl stop 2>/dev/null || true
sudo launchctl unload -w /System/Library/LaunchDaemons/org.apache.httpd.plist 2>/dev/null || true

# -----------------------------
# Install httpd
# -----------------------------
if ! brew list httpd >/dev/null 2>&1; then
    printf "%b\n" "${GREEN}Installing httpd...${RESET}"
    brew install httpd
else
    printf "%b\n" "${GREEN}httpd is already installed.${RESET}"
fi

# -----------------------------
# Install PHP
# -----------------------------
while true; do
    read -rp "$(printf "%b" "${GREEN}Enter PHP version to install (default 8.1): ${RESET}")" php_version
    php_version=${php_version:-8.1}
    
    if validate_php_version "$php_version"; then
        break
    else
        printf "%b\n" "${RED}Please enter a valid PHP version${RESET}"
    fi
done

if ! brew list php@"$php_version" >/dev/null 2>&1; then
    printf "%b\n" "${GREEN}Installing PHP ${php_version}...${RESET}"
    brew install php@"$php_version"
    brew services restart php@"$php_version"
    brew link --overwrite --force php@${php_version}
else
    printf "%b\n" "${YELLOW}PHP %s is already installed. Skipping.${RESET}" "$php_version"
    brew services restart php@"$php_version"
fi

# -----------------------------
# Check/Install Composer
# -----------------------------
if ! command -v composer >/dev/null 2>&1; then
    printf "%b\n" "${GREEN}Installing Composer...${RESET}"
    php -r "copy('https://getcomposer.org/installer', 'composer-setup.php');"
    
    if [ ! -f composer-setup.php ]; then
        printf "%b\n" "${RED}Failed to download composer-setup.php${RESET}"
        exit 1
    fi

    EXPECTED_HASH="$(curl -s https://composer.github.io/installer.sig)"
    ACTUAL_HASH=$(php -r "echo hash_file('sha384', 'composer-setup.php');")

    if [ "$EXPECTED_HASH" != "$ACTUAL_HASH" ]; then
        printf "%b\n" "${RED}Installer corrupt${RESET}"
        rm -f composer-setup.php
        exit 1
    else
        printf "%b\n" "${GREEN}Installer verified${RESET}"
    fi

    php composer-setup.php
    rm -f composer-setup.php
    sudo mv composer.phar /opt/homebrew/bin/composer
    sudo chmod +x /opt/homebrew/bin/composer
    printf "%b\n" "${GREEN}Composer installed successfully${RESET}"
else
    printf "%b\n" "${YELLOW}Composer already installed${RESET}"
fi

# -----------------------------
# Output PHP version
# -----------------------------
printf "%b\n" "${GREEN}Current PHP version:${RESET}"
php -v

# -----------------------------
# Increase PHP memory limit
# -----------------------------
if [ -d "/opt/homebrew/etc/php/$php_version" ]; then
    PHP_INI="/opt/homebrew/etc/php/$php_version/php.ini"
elif [ -d "/usr/local/etc/php/$php_version" ]; then
    PHP_INI="/usr/local/etc/php/$php_version/php.ini"
else
    printf "%b\n" "${RED}Could not find PHP configuration directory${RESET}"
    exit 1
fi
if grep -q "memory_limit = -1" "$PHP_INI"; then
    printf "%b\n" "${YELLOW}memory_limit already set to -1${RESET}"
else
    sed -i '' 's/memory_limit = .*/memory_limit = -1/' "$PHP_INI"
    printf "%b\n" "${GREEN}memory_limit updated to -1${RESET}"
fi

# -----------------------------
# Start Homebrew httpd
# -----------------------------
printf "%b\n" "${GREEN}Starting Homebrew httpd service...${RESET}"
brew services restart httpd

# -----------------------------
# Apache configuration
# -----------------------------
APACHE_CONFIG="/opt/homebrew/etc/httpd/httpd.conf"
APACHE_BACKUP="${APACHE_CONFIG}.bak"

# create a single backup
if [ ! -f "$APACHE_BACKUP" ]; then
    cp "$APACHE_CONFIG" "$APACHE_BACKUP"
    printf "%b\n" "${GREEN}Backup created at $APACHE_BACKUP${RESET}"
else
    printf "%b\n" "${YELLOW}Backup already exists at $APACHE_BACKUP${RESET}"
fi

# -----------------------------
# Enable modules
# -----------------------------
enable_module() {
    local module="$1"
    local name="$2"
    if grep -q "^[[:space:]]*#LoadModule $module" "$APACHE_CONFIG"; then
        sed -i '' "s|^[[:space:]]*#LoadModule $module|LoadModule $module|" "$APACHE_CONFIG"
        printf "%b\n" "${GREEN}Enabled $name in httpd.conf${RESET}"
    else
        printf "%b\n" "${YELLOW}$name already enabled in httpd.conf${RESET}"
    fi
}

enable_module "deflate_module lib/httpd/modules/mod_deflate.so" "deflate_module"
enable_module "rewrite_module lib/httpd/modules/mod_rewrite.so" "rewrite_module"
enable_module "vhost_alias_module lib/httpd/modules/mod_vhost_alias.so" "vhost_alias_module"

# -----------------------------
# Enable VirtualHosts include
# -----------------------------
VHOSTS_LINE="/opt/homebrew/etc/httpd/extra/httpd-vhosts.conf"

if grep -qE "^[[:space:]]*#[[:space:]]*Include[[:space:]]+$VHOSTS_LINE" "$APACHE_CONFIG"; then
    sed -i '' \
        -E "s|^[[:space:]]*#[[:space:]]*(Include[[:space:]]+$VHOSTS_LINE)|\1|" \
        "$APACHE_CONFIG"

    printf "%b\n" "${GREEN}Enabled VirtualHosts include${RESET}"
elif grep -qE "^[[:space:]]*Include[[:space:]]+$VHOSTS_LINE" "$APACHE_CONFIG"; then
    printf "%b\n" "${GREEN}VirtualHosts include already enabled${RESET}"
else
    printf "%b\n" "${YELLOW}VirtualHosts include not found in httpd.conf${RESET}"
fi

# -----------------------------
# Add PHP module after rewrite_module
# -----------------------------
if ! grep -q "LoadModule php_module /opt/homebrew/opt/php@$php_version/lib/httpd/modules/libphp.so" "$APACHE_CONFIG"; then
    sed -i '' "/^[[:space:]]*LoadModule rewrite_module lib\/httpd\/modules\/mod_rewrite.so/a\\
LoadModule php_module /opt/homebrew/opt/php@$php_version/lib/httpd/modules/libphp.so
" "$APACHE_CONFIG"
    printf "%b\n" "${GREEN}Added PHP module to httpd.conf${RESET}"
else
    printf "%b\n" "${YELLOW}PHP module already enabled in httpd.conf${RESET}"
fi

# -----------------------------
# Change Apache user/group
# -----------------------------
CURRENT_USER=$(whoami)
sed -i '' "s|^[[:space:]]*User .*|User $CURRENT_USER|" "$APACHE_CONFIG"
sed -i '' "s|^[[:space:]]*Group .*|Group staff|" "$APACHE_CONFIG"
printf "%b\n" "${GREEN}Apache user/group set to $CURRENT_USER/staff${RESET}"

# -----------------------------
# Change Apache port (optional)
# -----------------------------
apache_port=8080
printf "%b\n" "${YELLOW}Warning: Change Apache port to 80 or else will have to include port number in URL (e.g., http://localhost:PORT)${RESET}"
read -rp "Change Apache port? (y/n, default n): " change_port
if [[ "$change_port" =~ ^[Yy]$ ]]; then
    read -rp "Enter port (default 8080): " new_port
    apache_port=${new_port:-8080}
    sed -i '' "s|^[[:space:]]*Listen .*|Listen $apache_port|" "$APACHE_CONFIG"
    printf "%b\n" "${GREEN}Apache listening on port $apache_port${RESET}"
else
    apache_port=$(grep -i "^[[:space:]]*Listen" "$APACHE_CONFIG" | awk '{print $2}')
    printf "%b\n" "${GREEN}Current port is $apache_port${RESET}"
fi

# -----------------------------
# Add index.php to DirectoryIndex
# -----------------------------
if ! grep -q 'DirectoryIndex .*index\.php' "$APACHE_CONFIG"; then
    sed -i '' '/^[[:space:]]*DirectoryIndex /s|$| index.php|' "$APACHE_CONFIG"
    printf "%b\n" "${GREEN}Added index.php to DirectoryIndex${RESET}"
else
    printf "%b\n" "${YELLOW}DirectoryIndex already includes index.php${RESET}"
fi

# -----------------------------
# Add FilesMatch for PHP
# -----------------------------
if ! grep -qE '<FilesMatch[[:space:]]*\\\.php\$>' "$APACHE_CONFIG"; then
    cat >> "$APACHE_CONFIG" <<'EOF'

<FilesMatch \.php$>
    SetHandler application/x-httpd-php
</FilesMatch>
EOF

    printf "%b\n" "${GREEN}Added FilesMatch for PHP${RESET}"
else
    printf "%b\n" "${GREEN}FilesMatch for PHP already exists${RESET}"
fi

# -----------------------------
# Set ServerName to localhost
# -----------------------------
sed -i '' "s|^[[:space:]]*#ServerName .*|ServerName localhost|" "$APACHE_CONFIG"
printf "%b\n" "${GREEN}Set ServerName to localhost${RESET}"

# -----------------------------
# Change AllowOverride to All for /opt/homebrew/var/www
# -----------------------------
sed -i '' '/<Directory "\/opt\/homebrew\/var\/www">/,/<\/Directory>/ s|AllowOverride .*|AllowOverride All|' "$APACHE_CONFIG"
printf "%b\n" "${GREEN}AllowOverride set to All for /opt/homebrew/var/www${RESET}"

# -----------------------------
# Check/install MySQL
# -----------------------------
printf "%b\n" "${GREEN}Enter MySQL version to install (8.0 ~ 8.4)${RESET}"
read -rp "$(printf "%b" "${GREEN}Enter MySQL version to install (default 8.0): ${RESET}")" mysql_version
mysql_version=${mysql_version:-8.0}

if brew list | grep -q "^mysql@${mysql_version}"; then
    printf "%b\n" "${YELLOW}MySQL is already installed${RESET}"
    if ! check_service_status "mysql"; then
        printf "%b\n" "${GREEN}Starting MySQL service...${RESET}"
        brew services start mysql@${mysql_version} 2>/dev/null || brew services start mysql
        brew link mysql@${mysql_version}
    fi
else
    printf "%b\n" "${GREEN}Installing MySQL ${mysql_version}...${RESET}"
    if brew install mysql@${mysql_version}; then
        printf "%b\n" "${GREEN}Starting MySQL service...${RESET}"
        brew services start mysql@${mysql_version}
        for i in {1..30}; do
            if check_service_status "mysql@${mysql_version}" || check_service_status "mysql"; then
                printf "%b\n" "${GREEN}MySQL is running${RESET}"
                break
            fi
            sleep 1
        done
        brew link mysql@${mysql_version}
    else
        printf "%b\n" "${RED}Failed to install MySQL${RESET}"
        exit 1
    fi
fi

# -----------------------------
# Magento project via Composer
# -----------------------------
read -rp "Do you want to create a new Magento project? (y/n, default y): " create_project
create_project=${create_project:-y}

TARGET_DIR=""
project_name=""

if [[ "$create_project" =~ ^[Yy]$ ]]; then
    read -rp "Enter Magento project directory (default: magento2): " project_dir
    project_name=${project_dir:-magento2}
    TARGET_DIR="$HOME/Documents/magento-projects/${project_name}"

    mkdir -p "$HOME/Documents/magento-projects"

    if [ -d "$TARGET_DIR" ] && [ "$(ls -A "$TARGET_DIR" 2>/dev/null)" ]; then
        printf "%b\n" "${YELLOW}Directory ${TARGET_DIR} is not empty. Skipping Magento installation.${RESET}"
    else
        printf "%b\n" "${GREEN}Creating Magento project at ${TARGET_DIR}...${RESET}"
        if composer create-project \
            --repository=https://repo.magento.com/ \
            magento/project-community-edition \
            "$TARGET_DIR"; then
            printf "%b\n" "${GREEN}Magento project created at ${TARGET_DIR}${RESET}"
        else
            printf "%b\n" "${RED}Failed to create Magento project. Please check your Composer credentials.${RESET}"
            exit 1
        fi
    fi
    
else 
    read -rp "Enter the absolute path of the existing Magento project: " existing_path
    TARGET_DIR="${existing_path}"
    read -rp "Enter Magento project name (default: magento2): " project_name
    project_name=${project_name:-magento2}

    if [ ! -d "$TARGET_DIR" ]; then
        printf "%b\n" "${RED}Directory ${TARGET_DIR} does not exist. Exiting.${RESET}"
        exit 1 
    fi
fi

# -----------------------------
# Add virtual host
# -----------------------------
VHOSTS_PATH="/opt/homebrew/etc/httpd/extra/httpd-vhosts.conf"
SERVER_DOMAIN="${project_name}.loc"

if ! grep -q "ServerName ${SERVER_DOMAIN}" "$VHOSTS_PATH"; then
    read -rp "Server admin email (default: serveradmin@yopmail.com): " server_admin_email
    server_admin_email=${server_admin_email:-serveradmin@yopmail.com}

    cat >> "$VHOSTS_PATH" <<EOL
<VirtualHost *:${apache_port}>
    ServerAdmin ${server_admin_email}
    DocumentRoot "${TARGET_DIR}/pub"
    ServerName ${SERVER_DOMAIN}
    ServerAlias www.${SERVER_DOMAIN}
    ErrorLog "${TARGET_DIR}/error_log"
    CustomLog "${TARGET_DIR}/access_log" common
</VirtualHost>

<Directory "${TARGET_DIR}/pub">
    Options Indexes FollowSymLinks MultiViews
    AllowOverride All
    Require all granted
    Header set Access-Control-Allow-Origin "*"
    Header set Access-Control-Allow-Headers "Origin, X-Requested-With, Content-Type, Accept"
    Header set Access-Control-Allow-Credentials true
</Directory>
EOL
fi

# -----------------------------
# Create database
# -----------------------------
read -rp "Do you want to create a database for Magento? (y/n, default n): " create_db

read -rp "Database name (default: magento2): " db_name
db_name=${db_name:-magento2}

read -rp "Database user (default: magento): " db_user
db_user=${db_user:-magento}

read -rp "Database user password: " db_password

if [[ "$create_db" =~ ^[Yy]$ ]]; then
    if ! check_service_status "mysql" && ! check_service_status "mysql@${mysql_version}"; then
        printf "%b\n" "${RED}MySQL service is not running. Please start it first.${RESET}"
        printf "%b\n" "${YELLOW}Try: brew services start mysql@${mysql_version}${RESET}"
        exit 1
    fi

    read -rp "Does MySQL root user have a password? (y/n, default n): " root_has_password
    root_has_password=${root_has_password:-n}

    if [[ "$root_has_password" =~ ^[Yy]$ ]]; then
        read -rsp "Enter MySQL root password: " root_password
        echo

        MYSQL_CMD=(mysql -u root -p"$root_password")
    else
        MYSQL_CMD=(mysql -u root)
    fi

    if "${MYSQL_CMD[@]}" <<MYSQL_SCRIPT
CREATE DATABASE IF NOT EXISTS ${db_name};
FLUSH PRIVILEGES;
CREATE USER IF NOT EXISTS '${db_user}'@'localhost' IDENTIFIED BY '${db_password}';
GRANT ALL PRIVILEGES ON ${db_name}.* TO '${db_user}'@'localhost';
FLUSH PRIVILEGES;
SET GLOBAL log_bin_trust_function_creators = 1;
MYSQL_SCRIPT
    then
        printf "%b\n" "${GREEN}Database '${db_name}' created successfully${RESET}"
    else
        printf "%b\n" "${RED}Failed to create database. Please check your MySQL credentials.${RESET}"
        exit 1
    fi
else
    printf "%b\n" "${YELLOW}Skipping database creation${RESET}"
fi

# -----------------------------
# Add localhost entry
# -----------------------------
HOST_ENTRY="127.0.0.1 ${SERVER_DOMAIN}"
HOSTS_FILE="/etc/hosts"

if ! grep -q "$HOST_ENTRY" "$HOSTS_FILE"; then
    echo "$HOST_ENTRY" | sudo tee -a "$HOSTS_FILE" >/dev/null
    printf "%b\n" "${GREEN}Added hosts entry: $HOST_ENTRY${RESET}"
else
    printf "%b\n" "${YELLOW}Hosts entry already exists: $HOST_ENTRY${RESET}"
fi

#-----------------------------
# Install Opensearch / Elasticsearch7
#-----------------------------
read -rp "Do you want to install Opensearch/Elasticsearch7? (Type opensearch for Opensearch, elasticsearch7 for Elasticsearch7, N to skip): " search_engine
while true; do
    if [[ "$search_engine" == "opensearch" || "$search_engine" == "elasticsearch7" || "$search_engine" == "N" ]]; then
        break
    else
        printf "%b\n" "${RED}Invalid input. Please type opensearch for Opensearch or elasticsearch for Elasticsearch7.${RESET}"
        read -rp "Do you want to install Opensearch/Elasticsearch7? (Type opensearch for Opensearch, elasticsearch for Elasticsearch7): " search_engine
    fi
done

if [[ "$search_engine" == "opensearch" ]]; then
    if ! brew list opensearch >/dev/null 2>&1; then
        printf "%b\n" "${GREEN}Installing Opensearch...${RESET}"
        brew install opensearch
        brew services start opensearch
    else
        printf "%b\n" "${YELLOW}Opensearch is already installed.${RESET}"
    fi
elif [[ "$search_engine" == "elasticsearch" ]]; then
    printf "%b\n" "${GREEN}Installing Elasticsearch7...${RESET}"
    curl -O https://artifacts.elastic.co/downloads/elasticsearch/elasticsearch-7.17.18-darwin-x86_64.tar.gz
    curl https://artifacts.elastic.co/downloads/elasticsearch/elasticsearch-7.17.18-darwin-x86_64.tar.gz.sha512 | shasum -a 512 -c -
    tar -xzf elasticsearch-7.17.18-darwin-x86_64.tar.gz
    cd elasticsearch-7.17.18
    bin/elasticsearch &
    cd ..
    printf "%b\n" "${GREEN}Elasticsearch7 installed and started.${RESET}"
fi

#-----------------------------
# Install magento 
#-----------------------------
printf "%b\n" "${GREEN}Installing Magento data...${RESET}"
cd "$TARGET_DIR" || exit 1

if [[ ! "$create_project" =~ ^[Yy]$ ]]; then
    read -rp "Enter magento public key: " magento_public_key
    read -rp "Enter magento private key: " magento_private_key
    cat <<EOF > auth.json
{
    "http-basic": {
        "repo.magento.com": {
            "username": "${magento_public_key}",
            "password": "${magento_private_key}"
        }
    }
}
EOF
composer install 
fi

read -rp "Enter admin username (default: admin): " admin_user
admin_user=${admin_user:-admin}
read -rp "Enter admin password (default: admin123): " admin_password
admin_password=${admin_password:-admin123}
read -rp "Enter search engine to use (opensearch/elasticsearch7, default: opensearch): " search_engine_to_use
search_engine_to_use=${search_engine_to_use:-opensearch}
magento_search_engine_prefix=""
if [[ "$search_engine_to_use" == "elasticsearch7" ]]; then
  magento_search_engine_prefix="elasticsearch"
else
  magento_search_engine_prefix="opensearch"
fi

bin/magento setup:install \
--base-url="http://${SERVER_DOMAIN}:${apache_port}" \
--db-host=localhost \
--db-name=${db_name} \
--db-user=${db_user} \
--db-password=${db_password} \
--admin-firstname=admin \
--admin-lastname=admin \
--admin-email=admin@admin.com \
--admin-user=${admin_user} \
--admin-password=${admin_password} \
--language=en_US \
--currency=USD \
--timezone=America/Chicago \
--use-rewrites=1 \
--search-engine=${search_engine_to_use} \
--${magento_search_engine_prefix}-host=localhost \
--${magento_search_engine_prefix}-port=9200 \
--${magento_search_engine_prefix}-index-prefix=${SERVER_DOMAIN} \
--${magento_search_engine_prefix}-timeout=15

bin/magento config:set web/secure/use_in_frontend 0
bin/magento config:set web/secure/use_in_adminhtml 0

brew services restart httpd
