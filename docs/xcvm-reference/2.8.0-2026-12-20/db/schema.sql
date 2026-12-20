/*M!999999\- enable the sandbox mode */ 

/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;
/*!40103 SET @OLD_TIME_ZONE=@@TIME_ZONE */;
/*!40103 SET TIME_ZONE='+00:00' */;
/*!40014 SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0 */;
/*!40014 SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0 */;
/*!40101 SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='NO_AUTO_VALUE_ON_ZERO' */;
/*M!100616 SET @OLD_NOTE_VERBOSITY=@@NOTE_VERBOSITY, NOTE_VERBOSITY=0 */;
DROP TABLE IF EXISTS `access_codes`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `access_codes` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `code` varchar(255) DEFAULT NULL,
  `type` tinyint(4) DEFAULT 0,
  `enabled` tinyint(4) DEFAULT 0,
  `groups` mediumtext DEFAULT NULL,
  `whitelist` mediumtext DEFAULT NULL,
  PRIMARY KEY (`id`) USING BTREE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `activation_codes`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `activation_codes` (
  `id` int(11) unsigned NOT NULL AUTO_INCREMENT,
  `activation_code` varchar(50) NOT NULL,
  `batch_name` varchar(100) DEFAULT NULL,
  `subscriber_id` int(11) NOT NULL DEFAULT 0,
  `status` tinyint(1) NOT NULL DEFAULT 1 COMMENT '1=Ready/Stock, 2=Active/Bound, 0=Disabled',
  `created_by` int(11) NOT NULL DEFAULT 0,
  `package_id` int(11) DEFAULT NULL,
  `bouquets` mediumtext DEFAULT NULL,
  `is_adult` tinyint(1) NOT NULL DEFAULT 0,
  `is_trial` tinyint(1) NOT NULL DEFAULT 0,
  `purchase_cost` decimal(16,4) NOT NULL DEFAULT 0.0000,
  `dns_base` varchar(255) DEFAULT NULL,
  `forced_country` varchar(3) DEFAULT NULL,
  `max_connections` int(11) NOT NULL DEFAULT 1,
  `mac` varchar(50) DEFAULT NULL,
  `device_id` varchar(100) DEFAULT NULL,
  `activated_at` int(11) DEFAULT NULL,
  `created_at` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `idx_activation_code` (`activation_code`),
  KEY `idx_created_by` (`created_by`),
  KEY `idx_subscriber_id` (`subscriber_id`),
  KEY `idx_batch_name` (`batch_name`),
  KEY `idx_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `admin_audit`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `admin_audit` (
  `id` bigint(20) NOT NULL AUTO_INCREMENT,
  `date` int(11) NOT NULL,
  `user_id` int(11) DEFAULT NULL,
  `username` varchar(50) DEFAULT NULL,
  `ip` varchar(64) DEFAULT NULL,
  `source` varchar(8) NOT NULL,
  `action` varchar(64) NOT NULL,
  `result` tinyint(1) DEFAULT NULL,
  `detail` text DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `date` (`date`),
  KEY `user_id` (`user_id`),
  KEY `action` (`action`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `alert_channels`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `alert_channels` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `type` varchar(16) NOT NULL,
  `name` varchar(64) NOT NULL,
  `enabled` tinyint(1) NOT NULL DEFAULT 1,
  `config` text DEFAULT NULL,
  `created` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `alert_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `alert_log` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `date` int(11) NOT NULL,
  `rule` varchar(32) NOT NULL,
  `kind` varchar(16) NOT NULL,
  `title` varchar(255) DEFAULT NULL,
  `text` text DEFAULT NULL,
  `results` text DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `date` (`date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `alert_rules`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `alert_rules` (
  `rule` varchar(32) NOT NULL,
  `enabled` tinyint(1) NOT NULL DEFAULT 1,
  `threshold` int(11) NOT NULL DEFAULT 0,
  `minutes` int(11) NOT NULL DEFAULT 0,
  `channels` text DEFAULT NULL,
  PRIMARY KEY (`rule`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `alert_state`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `alert_state` (
  `rule` varchar(32) NOT NULL,
  `subject` varchar(64) NOT NULL,
  `label` varchar(255) DEFAULT NULL,
  `active` tinyint(1) NOT NULL DEFAULT 0,
  `since` int(11) NOT NULL DEFAULT 0,
  `notified` tinyint(1) NOT NULL DEFAULT 0,
  `sent` tinyint(1) NOT NULL DEFAULT 0,
  `fired_at` int(11) NOT NULL DEFAULT 0,
  PRIMARY KEY (`rule`,`subject`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `api_tokens`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `api_tokens` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `user_id` int(11) NOT NULL,
  `name` varchar(64) NOT NULL,
  `hash` char(64) NOT NULL,
  `prefix` varchar(16) NOT NULL,
  `scope` varchar(16) NOT NULL DEFAULT 'full',
  `allow_sql` tinyint(1) NOT NULL DEFAULT 0,
  `ips` text DEFAULT NULL,
  `expires` int(11) DEFAULT NULL,
  `last_used` int(11) DEFAULT NULL,
  `last_ip` varchar(64) DEFAULT NULL,
  `created` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `hash` (`hash`),
  KEY `user_id` (`user_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `backup_targets`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `backup_targets` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `type` varchar(16) NOT NULL,
  `name` varchar(64) NOT NULL,
  `enabled` tinyint(1) NOT NULL DEFAULT 1,
  `keep` int(11) NOT NULL DEFAULT 0,
  `config` text DEFAULT NULL,
  `created` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `blocked_asns`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `blocked_asns` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `asn` int(5) DEFAULT 0,
  `isp` varchar(256) DEFAULT NULL,
  `domain` varchar(256) DEFAULT NULL,
  `country` varchar(16) DEFAULT NULL,
  `num_ips` int(16) DEFAULT 0,
  `type` varchar(64) DEFAULT NULL,
  `blocked` tinyint(4) DEFAULT 0,
  PRIMARY KEY (`id`) USING BTREE,
  UNIQUE KEY `asn` (`asn`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `blocked_ips`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `blocked_ips` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `ip` varchar(39) DEFAULT NULL,
  `notes` mediumtext DEFAULT NULL,
  `date` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `ip_2` (`ip`),
  UNIQUE KEY `ip_3` (`ip`),
  KEY `ip` (`ip`),
  KEY `date` (`date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `blocked_isps`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `blocked_isps` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `isp` mediumtext DEFAULT NULL,
  `blocked` tinyint(4) DEFAULT 0,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `blocked_uas`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `blocked_uas` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `user_agent` varchar(255) DEFAULT NULL,
  `exact_match` int(11) DEFAULT 0,
  `attempts_blocked` int(11) DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `exact_match` (`exact_match`),
  KEY `user_agent` (`user_agent`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `bouquets`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `bouquets` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `bouquet_name` mediumtext DEFAULT NULL,
  `bouquet_channels` mediumtext DEFAULT NULL,
  `bouquet_movies` mediumtext DEFAULT NULL,
  `bouquet_radios` mediumtext DEFAULT NULL,
  `bouquet_series` mediumtext DEFAULT NULL,
  `bouquet_order` int(16) DEFAULT 0,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `category_template_items`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `category_template_items` (
  `id` bigint(20) unsigned NOT NULL AUTO_INCREMENT,
  `template_id` int(10) unsigned NOT NULL,
  `category_id` int(10) unsigned NOT NULL COMMENT 'Category id from streams_categories',
  `category_type` enum('live','movie','series','radio') NOT NULL,
  `sort_order` int(10) unsigned NOT NULL DEFAULT 1 COMMENT 'Category display sort order',
  `is_visible` tinyint(1) NOT NULL DEFAULT 1 COMMENT '1 = visible, 0 = hidden',
  `custom_name` varchar(255) DEFAULT NULL COMMENT 'Custom alias name if set',
  PRIMARY KEY (`id`),
  KEY `idx_template` (`template_id`),
  KEY `idx_category` (`category_id`),
  CONSTRAINT `fk_template_items` FOREIGN KEY (`template_id`) REFERENCES `category_templates` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `category_templates`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `category_templates` (
  `id` int(10) unsigned NOT NULL AUTO_INCREMENT,
  `owner_id` int(10) unsigned NOT NULL COMMENT 'Owner reseller or admin from users table',
  `name` varchar(150) NOT NULL COMMENT 'Template name',
  `is_system` tinyint(1) DEFAULT 0 COMMENT '1 = System template approved by admin',
  `is_shared` tinyint(1) DEFAULT 0 COMMENT '1 = Shared with sub-resellers',
  `live_count` int(10) unsigned DEFAULT 0,
  `vod_count` int(10) unsigned DEFAULT 0,
  `series_count` int(10) unsigned DEFAULT 0,
  `radio_count` int(10) unsigned DEFAULT 0,
  `created_at` datetime NOT NULL,
  `updated_at` datetime NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_owner` (`owner_id`),
  KEY `idx_is_system` (`is_system`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `cluster_audit`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `cluster_audit` (
  `id` bigint(20) unsigned NOT NULL AUTO_INCREMENT,
  `time` int(11) NOT NULL,
  `server_id` int(11) DEFAULT NULL,
  `actor` varchar(64) DEFAULT NULL,
  `event` varchar(64) NOT NULL,
  `detail` text DEFAULT NULL,
  `ip` varchar(45) DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `time` (`time`),
  KEY `server_time` (`server_id`,`time`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `cluster_changes`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `cluster_changes` (
  `id` bigint(20) unsigned NOT NULL AUTO_INCREMENT,
  `section` varchar(32) NOT NULL,
  `op` varchar(8) NOT NULL,
  `kind` varchar(16) NOT NULL,
  `value` varchar(255) NOT NULL,
  `time` int(11) NOT NULL,
  PRIMARY KEY (`id`),
  KEY `section_id` (`section`,`id`),
  KEY `time` (`time`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `cluster_commands`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `cluster_commands` (
  `id` bigint(20) unsigned NOT NULL AUTO_INCREMENT,
  `server_id` int(11) NOT NULL,
  `seq` bigint(20) unsigned NOT NULL,
  `cmd_id` char(32) NOT NULL,
  `type` varchar(32) NOT NULL,
  `action` varchar(32) DEFAULT NULL,
  `class` char(1) NOT NULL DEFAULT 'G',
  `dedupe_key` varchar(128) DEFAULT NULL,
  `payload` mediumblob NOT NULL,
  `sig` binary(64) NOT NULL,
  `state` varchar(16) NOT NULL DEFAULT 'queued',
  `created_at` int(11) NOT NULL,
  `exp` int(11) NOT NULL,
  `delivered_at` int(11) DEFAULT NULL,
  `acked_at` int(11) DEFAULT NULL,
  `result` mediumblob DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `cmd_id` (`cmd_id`),
  UNIQUE KEY `server_seq` (`server_id`,`seq`),
  UNIQUE KEY `server_dedupe` (`server_id`,`dedupe_key`),
  KEY `server_state_seq` (`server_id`,`state`,`seq`),
  KEY `exp` (`exp`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `cluster_enrol_codes`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `cluster_enrol_codes` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `server_id` int(11) NOT NULL,
  `lookup` binary(32) NOT NULL,
  `keys_sealed` varbinary(1024) NOT NULL,
  `row_mac` binary(32) NOT NULL,
  `attempts` tinyint(3) unsigned NOT NULL DEFAULT 0,
  `created_by` int(11) DEFAULT NULL,
  `created_at` int(11) NOT NULL,
  `exp` int(11) NOT NULL,
  `used_at` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `lookup` (`lookup`),
  KEY `server_id` (`server_id`),
  KEY `exp` (`exp`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `cluster_enrol_requests`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `cluster_enrol_requests` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `server_id` int(11) NOT NULL,
  `code_id` int(11) DEFAULT NULL,
  `node_uuid` char(36) NOT NULL,
  `node_sign_pub` binary(32) NOT NULL,
  `node_box_pub` binary(32) NOT NULL,
  `agent_eph_pub` binary(32) DEFAULT NULL,
  `attest` varbinary(64) DEFAULT NULL,
  `state` varchar(20) NOT NULL DEFAULT 'pending_approval',
  `created_at` int(11) NOT NULL,
  `decided_at` int(11) DEFAULT NULL,
  `decided_by` int(11) DEFAULT NULL,
  `reply` mediumblob DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `server_id` (`server_id`),
  KEY `state` (`state`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `cluster_meta`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `cluster_meta` (
  `name` varchar(64) NOT NULL,
  `value` mediumtext DEFAULT NULL,
  `updated_at` int(11) NOT NULL,
  PRIMARY KEY (`name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `cluster_node_epochs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `cluster_node_epochs` (
  `server_id` int(11) NOT NULL,
  `epoch` int(10) unsigned NOT NULL,
  `record` varbinary(2048) NOT NULL,
  `token_sealed` varbinary(4096) DEFAULT NULL,
  `agent_eph_pub` binary(32) DEFAULT NULL,
  `nbf` int(11) NOT NULL,
  `exp` int(11) NOT NULL,
  `refresh_at` int(11) NOT NULL,
  `used` tinyint(1) NOT NULL DEFAULT 0,
  `created_at` int(11) NOT NULL,
  PRIMARY KEY (`server_id`,`epoch`),
  KEY `exp` (`exp`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `cluster_nodes`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `cluster_nodes` (
  `server_id` int(11) NOT NULL,
  `node_uuid` char(36) NOT NULL,
  `state` varchar(16) NOT NULL DEFAULT 'enrolling',
  `mode` tinyint(3) unsigned NOT NULL DEFAULT 0,
  `flows` int(10) unsigned NOT NULL DEFAULT 0,
  `root_ready` tinyint(1) NOT NULL DEFAULT 0,
  `features` varchar(255) DEFAULT NULL,
  `audit` text DEFAULT NULL,
  `gen` int(10) unsigned NOT NULL DEFAULT 1,
  `node_sign_pub` binary(32) DEFAULT NULL,
  `node_box_pub` binary(32) DEFAULT NULL,
  `attest` varbinary(64) DEFAULT NULL,
  `instance_id` varchar(64) DEFAULT NULL,
  `boot_id` varchar(64) DEFAULT NULL,
  `agent_version` varchar(32) DEFAULT NULL,
  `arch` varchar(8) DEFAULT NULL,
  `install_id` varchar(64) DEFAULT NULL,
  `proto` smallint(5) unsigned NOT NULL DEFAULT 0,
  `epoch` int(10) unsigned NOT NULL DEFAULT 0,
  `token_exp` int(11) DEFAULT NULL,
  `enrol_deadline` int(11) DEFAULT NULL,
  `last_seen_at` bigint(20) DEFAULT NULL,
  `clock_offset_ms` int(11) DEFAULT NULL,
  `useq_p0` bigint(20) unsigned NOT NULL DEFAULT 0,
  `useq_p1` bigint(20) unsigned NOT NULL DEFAULT 0,
  `cmd_seq` bigint(20) unsigned NOT NULL DEFAULT 0,
  `policy_ver` int(10) unsigned NOT NULL DEFAULT 0,
  `main_port` smallint(5) unsigned DEFAULT NULL,
  `quarantine_reason` varchar(255) DEFAULT NULL,
  `db_revoked_at` int(11) DEFAULT NULL,
  `relay_down_since` int(11) DEFAULT NULL,
  `relay_error` varchar(255) DEFAULT NULL,
  `digest_n1` varchar(255) DEFAULT NULL,
  `p0_lag_since` int(11) DEFAULT NULL,
  `p1_lag_since` int(11) DEFAULT NULL,
  `unreachable_urls` varchar(1024) DEFAULT NULL,
  `row_mac` binary(32) DEFAULT NULL,
  `created_at` int(11) NOT NULL,
  `updated_at` int(11) NOT NULL,
  PRIMARY KEY (`server_id`),
  UNIQUE KEY `node_uuid` (`node_uuid`),
  KEY `state` (`state`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `cluster_nonces`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `cluster_nonces` (
  `node` varchar(48) NOT NULL,
  `nonce` binary(16) NOT NULL,
  `exp` int(11) NOT NULL,
  PRIMARY KEY (`node`,`nonce`),
  KEY `exp` (`exp`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `cluster_reservations`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `cluster_reservations` (
  `id` char(32) NOT NULL,
  `identity` varchar(267) NOT NULL,
  `server_id` int(11) NOT NULL,
  `stream_id` int(11) DEFAULT NULL,
  `created_at` int(11) NOT NULL,
  `exp` int(11) NOT NULL,
  PRIMARY KEY (`id`),
  KEY `identity` (`identity`),
  KEY `exp` (`exp`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `cluster_stream_ver`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `cluster_stream_ver` (
  `server_id` int(11) NOT NULL,
  `stream_id` int(11) NOT NULL,
  `ver` bigint(20) unsigned NOT NULL DEFAULT 1,
  `updated_at` int(11) NOT NULL,
  PRIMARY KEY (`server_id`,`stream_id`),
  KEY `server_ver` (`server_id`,`ver`),
  KEY `stream_id` (`stream_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `connection_retirements`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `connection_retirements` (
  `id` bigint(20) unsigned NOT NULL AUTO_INCREMENT,
  `server_id` int(11) NOT NULL,
  `uuid` varchar(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  `generation` varchar(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  `date_start` int(11) NOT NULL,
  `retired_at` int(11) NOT NULL,
  `retire_token` char(32) CHARACTER SET ascii COLLATE ascii_bin DEFAULT NULL,
  `command_id` char(32) DEFAULT NULL,
  `notify_done` tinyint(4) NOT NULL DEFAULT 0,
  `retry_at` int(11) NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  UNIQUE KEY `lifecycle` (`server_id`,`uuid`,`generation`),
  KEY `pending` (`notify_done`,`retry_at`,`id`),
  KEY `retired_done` (`notify_done`,`retired_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `crontab`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `crontab` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `filename` varchar(255) DEFAULT NULL,
  `time` varchar(128) DEFAULT '* * * * *',
  `enabled` int(11) DEFAULT 0,
  `role` enum('all','main','legacy') NOT NULL DEFAULT 'all',
  PRIMARY KEY (`id`),
  KEY `enabled` (`enabled`),
  KEY `filename` (`filename`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `detect_restream`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `detect_restream` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `ip` varchar(255) DEFAULT NULL,
  `blocked` tinyint(1) DEFAULT NULL,
  `ports_open` mediumtext DEFAULT NULL,
  `time` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `detect_restream_logs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `detect_restream_logs` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `user_id` int(11) DEFAULT NULL,
  `stream_id` int(11) DEFAULT NULL,
  `ip` varchar(255) DEFAULT NULL,
  `time` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `enigma2_actions`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `enigma2_actions` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `device_id` int(11) DEFAULT NULL,
  `type` mediumtext DEFAULT NULL,
  `key` mediumtext DEFAULT NULL,
  `command` mediumtext DEFAULT NULL,
  `command2` mediumtext DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `enigma2_devices`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `enigma2_devices` (
  `device_id` int(12) NOT NULL AUTO_INCREMENT,
  `mac` varchar(255) CHARACTER SET utf8mb3 COLLATE utf8mb3_unicode_ci DEFAULT NULL,
  `user_id` int(11) DEFAULT NULL,
  `modem_mac` varchar(255) DEFAULT NULL,
  `local_ip` varchar(255) DEFAULT NULL,
  `public_ip` varchar(255) DEFAULT NULL,
  `key_auth` varchar(255) DEFAULT NULL,
  `enigma_version` varchar(255) DEFAULT NULL,
  `cpu` varchar(255) DEFAULT NULL,
  `version` varchar(255) DEFAULT NULL,
  `lversion` mediumtext DEFAULT NULL,
  `token` varchar(32) DEFAULT NULL,
  `last_updated` int(11) DEFAULT NULL,
  `watchdog_timeout` int(11) DEFAULT NULL,
  `lock_device` tinyint(4) DEFAULT 1,
  `telnet_enable` tinyint(4) DEFAULT 1,
  `ftp_enable` tinyint(4) DEFAULT 1,
  `ssh_enable` tinyint(4) DEFAULT 1,
  `dns` varchar(255) DEFAULT NULL,
  `original_mac` varchar(255) DEFAULT NULL,
  `rc` tinyint(4) DEFAULT 1,
  `mac_filter` varchar(50) DEFAULT NULL,
  PRIMARY KEY (`device_id`),
  KEY `mac` (`mac`),
  KEY `user_id` (`user_id`),
  FULLTEXT KEY `search` (`mac_filter`,`public_ip`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `epg`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `epg` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `epg_name` varchar(255) DEFAULT NULL,
  `epg_file` varchar(300) DEFAULT NULL,
  `last_updated` int(11) DEFAULT NULL,
  `days_keep` int(11) DEFAULT 7,
  `data` longtext DEFAULT NULL,
  `offset` int(11) DEFAULT 0,
  `merge_config` mediumtext DEFAULT NULL,
  `merge_status` mediumtext DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `epg_channels`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `epg_channels` (
  `id` int(8) NOT NULL AUTO_INCREMENT,
  `epg_id` int(8) DEFAULT NULL,
  `channel_id` varchar(64) DEFAULT NULL,
  `name` varchar(256) DEFAULT NULL,
  `langs` mediumtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL,
  KEY `id` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `epg_data`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `epg_data` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `epg_id` int(11) DEFAULT NULL,
  `title` varchar(255) CHARACTER SET utf8mb3 COLLATE utf8mb3_unicode_ci DEFAULT NULL,
  `lang` varchar(10) CHARACTER SET utf8mb3 COLLATE utf8mb3_unicode_ci DEFAULT NULL,
  `start` int(11) DEFAULT NULL,
  `end` int(11) DEFAULT NULL,
  `description` mediumtext CHARACTER SET utf8mb3 COLLATE utf8mb3_unicode_ci DEFAULT NULL,
  `channel_id` varchar(50) CHARACTER SET utf8mb3 COLLATE utf8mb3_unicode_ci DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `epg_id` (`epg_id`),
  KEY `start` (`start`),
  KEY `end` (`end`),
  KEY `lang` (`lang`),
  KEY `channel_id` (`channel_id`),
  KEY `epg_merge_lookup` (`epg_id`,`channel_id`,`end`,`start`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `hmac_keys`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `hmac_keys` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `key` varchar(64) DEFAULT NULL,
  `notes` varchar(1024) DEFAULT NULL,
  `enabled` tinyint(4) DEFAULT 1,
  PRIMARY KEY (`id`) USING BTREE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `line_reminders`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `line_reminders` (
  `line_id` int(11) NOT NULL,
  `exp_date` int(11) NOT NULL,
  `days` int(11) NOT NULL,
  `sent` int(11) DEFAULT NULL,
  PRIMARY KEY (`line_id`,`exp_date`,`days`),
  KEY `exp_date` (`exp_date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `lines`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `lines` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `member_id` int(11) DEFAULT NULL,
  `username` varchar(255) DEFAULT NULL,
  `password` varchar(255) DEFAULT NULL,
  `last_ip` varchar(255) DEFAULT NULL,
  `exp_date` int(11) DEFAULT NULL,
  `admin_enabled` int(11) DEFAULT 1,
  `enabled` int(11) DEFAULT 1,
  `admin_notes` text DEFAULT NULL,
  `reseller_notes` text DEFAULT NULL,
  `bouquet_order_custom` tinyint(1) NOT NULL DEFAULT 0,
  `bouquet` mediumtext DEFAULT NULL,
  `allowed_outputs` mediumtext DEFAULT NULL,
  `max_connections` int(11) DEFAULT 1,
  `is_restreamer` tinyint(4) DEFAULT 0,
  `is_trial` tinyint(4) DEFAULT 0,
  `is_mag` tinyint(4) DEFAULT 0,
  `is_e2` tinyint(4) DEFAULT 0,
  `is_stalker` tinyint(4) DEFAULT 0,
  `is_isplock` tinyint(4) DEFAULT 0,
  `allowed_ips` mediumtext DEFAULT NULL,
  `allowed_ua` mediumtext DEFAULT NULL,
  `created_at` int(11) DEFAULT NULL,
  `pair_id` int(11) DEFAULT NULL,
  `force_server_id` int(11) DEFAULT 0,
  `as_number` varchar(30) DEFAULT NULL,
  `isp_desc` mediumtext DEFAULT NULL,
  `forced_country` varchar(3) DEFAULT NULL,
  `bypass_ua` tinyint(4) DEFAULT 0,
  `play_token` mediumtext DEFAULT NULL,
  `last_expiration_video` int(11) DEFAULT NULL,
  `package_id` int(11) DEFAULT NULL,
  `access_token` varchar(32) DEFAULT NULL,
  `contact` text DEFAULT NULL,
  `telegram` varchar(64) DEFAULT NULL,
  `last_activity` int(11) DEFAULT NULL,
  `last_activity_array` mediumtext DEFAULT NULL,
  `updated` timestamp NULL DEFAULT current_timestamp() ON UPDATE current_timestamp(),
  `is_activecode` tinyint(1) NOT NULL DEFAULT 0,
  `custom_data` mediumtext DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `member_id` (`member_id`),
  KEY `exp_date` (`exp_date`),
  KEY `is_restreamer` (`is_restreamer`),
  KEY `admin_enabled` (`admin_enabled`),
  KEY `enabled` (`enabled`),
  KEY `is_trial` (`is_trial`),
  KEY `created_at` (`created_at`),
  KEY `pair_id` (`pair_id`),
  KEY `is_mag` (`is_mag`),
  KEY `username` (`username`),
  KEY `password` (`password`),
  KEY `is_e2` (`is_e2`),
  KEY `idx_is_activecode` (`is_activecode`),
  KEY `order_default` (`id`,`is_mag`,`is_e2`),
  FULLTEXT KEY `search` (`username`,`admin_notes`,`reseller_notes`,`last_ip`,`contact`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `lines_activity`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `lines_activity` (
  `activity_id` int(11) NOT NULL AUTO_INCREMENT,
  `user_id` int(11) DEFAULT NULL,
  `stream_id` int(11) DEFAULT NULL,
  `server_id` int(11) DEFAULT NULL,
  `proxy_id` int(11) DEFAULT NULL,
  `user_agent` varchar(255) DEFAULT NULL,
  `user_ip` varchar(39) DEFAULT NULL,
  `container` varchar(50) DEFAULT NULL,
  `date_start` int(11) DEFAULT NULL,
  `date_end` int(11) DEFAULT NULL,
  `geoip_country_code` varchar(22) DEFAULT NULL,
  `isp` varchar(255) DEFAULT NULL,
  `external_device` varchar(255) DEFAULT NULL,
  `divergence` float DEFAULT 0,
  `hmac_id` tinyint(4) DEFAULT NULL,
  `hmac_identifier` varchar(255) DEFAULT NULL,
  PRIMARY KEY (`activity_id`),
  KEY `user_id` (`user_id`),
  KEY `stream_id` (`stream_id`),
  KEY `server_id` (`server_id`),
  KEY `date_end` (`date_end`),
  KEY `container` (`container`),
  KEY `geoip_country_code` (`geoip_country_code`),
  KEY `date_start` (`date_start`),
  KEY `date_start_2` (`date_start`,`date_end`),
  KEY `user_ip` (`user_ip`),
  KEY `user_agent` (`user_agent`),
  KEY `isp` (`isp`),
  KEY `parent_id` (`proxy_id`) USING BTREE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `lines_divergence`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `lines_divergence` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `uuid` varchar(32) DEFAULT NULL,
  `divergence` float DEFAULT NULL,
  PRIMARY KEY (`id`) USING BTREE,
  UNIQUE KEY `uuid` (`uuid`) USING BTREE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `lines_live`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `lines_live` (
  `activity_id` int(11) NOT NULL AUTO_INCREMENT,
  `user_id` int(11) DEFAULT NULL,
  `stream_id` int(11) DEFAULT NULL,
  `server_id` int(11) DEFAULT NULL,
  `proxy_id` int(11) DEFAULT NULL,
  `user_agent` varchar(255) DEFAULT NULL,
  `user_ip` varchar(39) DEFAULT NULL,
  `container` varchar(50) DEFAULT NULL,
  `pid` int(11) DEFAULT NULL,
  `active_pid` int(11) DEFAULT NULL,
  `date_start` int(11) DEFAULT NULL,
  `date_end` int(11) DEFAULT NULL,
  `geoip_country_code` varchar(22) DEFAULT NULL,
  `isp` varchar(255) DEFAULT NULL,
  `external_device` varchar(255) DEFAULT NULL,
  `divergence` float DEFAULT 0,
  `hls_last_read` int(11) DEFAULT NULL,
  `hls_end` tinyint(4) DEFAULT 0,
  `fingerprinting` tinyint(4) DEFAULT 0,
  `hmac_id` tinyint(4) DEFAULT NULL,
  `hmac_identifier` varchar(255) DEFAULT NULL,
  `uuid` varchar(32) DEFAULT NULL,
  `retire_token` char(32) CHARACTER SET ascii COLLATE ascii_bin DEFAULT NULL,
  PRIMARY KEY (`activity_id`),
  KEY `user_agent` (`user_agent`),
  KEY `user_ip` (`user_ip`),
  KEY `container` (`container`),
  KEY `pid` (`pid`),
  KEY `active_pid` (`active_pid`),
  KEY `geoip_country_code` (`geoip_country_code`),
  KEY `user_id` (`user_id`),
  KEY `stream_id` (`stream_id`),
  KEY `server_id` (`server_id`),
  KEY `date_start` (`date_start`),
  KEY `date_end` (`date_end`),
  KEY `hls_end` (`hls_end`),
  KEY `parent_id` (`proxy_id`) USING BTREE,
  KEY `fingerprinting` (`fingerprinting`),
  KEY `hmac_id` (`hmac_id`),
  KEY `hmac_identifier` (`hmac_identifier`),
  KEY `uuid` (`uuid`),
  KEY `idx_server_stream_hls` (`server_id`,`stream_id`,`hls_end`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `lines_logs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `lines_logs` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `stream_id` int(11) DEFAULT NULL,
  `user_id` int(11) DEFAULT NULL,
  `client_status` varchar(255) DEFAULT NULL,
  `query_string` mediumtext DEFAULT NULL,
  `user_agent` varchar(255) DEFAULT NULL,
  `ip` varchar(255) DEFAULT NULL,
  `extra_data` mediumtext DEFAULT NULL,
  `date` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `stream_id` (`stream_id`),
  KEY `user_id` (`user_id`),
  KEY `date` (`date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `login_logs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `login_logs` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `type` varchar(50) DEFAULT NULL,
  `access_code` int(11) DEFAULT NULL,
  `user_id` int(11) DEFAULT NULL,
  `status` varchar(50) DEFAULT NULL,
  `login_ip` varchar(255) DEFAULT NULL,
  `date` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `user_id` (`user_id`),
  KEY `date` (`date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `mag_claims`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `mag_claims` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `mag_id` int(11) DEFAULT NULL,
  `stream_id` int(11) DEFAULT NULL,
  `real_type` varchar(10) DEFAULT NULL,
  `date` datetime DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `mag_id` (`mag_id`),
  KEY `stream_id` (`stream_id`),
  KEY `real_type` (`real_type`),
  KEY `date` (`date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `mag_devices`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `mag_devices` (
  `mag_id` int(11) NOT NULL AUTO_INCREMENT,
  `user_id` int(11) DEFAULT NULL,
  `bright` int(10) DEFAULT 200,
  `contrast` int(10) DEFAULT 127,
  `saturation` int(10) DEFAULT 127,
  `aspect` mediumtext DEFAULT NULL,
  `video_out` varchar(20) DEFAULT 'rca',
  `volume` int(5) DEFAULT 50,
  `playback_buffer_bytes` int(50) DEFAULT 0,
  `playback_buffer_size` int(50) DEFAULT 0,
  `audio_out` int(5) DEFAULT 1,
  `mac` varchar(50) DEFAULT NULL,
  `ip` varchar(20) DEFAULT NULL,
  `ls` varchar(20) DEFAULT NULL,
  `ver` varchar(300) DEFAULT NULL,
  `lang` varchar(50) DEFAULT NULL,
  `locale` varchar(30) DEFAULT 'en_GB.utf8',
  `city_id` int(11) DEFAULT 0,
  `hd` int(10) DEFAULT 1,
  `main_notify` int(5) DEFAULT 1,
  `fav_itv_on` int(5) DEFAULT 0,
  `now_playing_start` int(50) DEFAULT NULL,
  `now_playing_type` int(11) DEFAULT 0,
  `now_playing_content` varchar(50) DEFAULT NULL,
  `time_last_play_tv` int(50) DEFAULT NULL,
  `time_last_play_video` int(50) DEFAULT NULL,
  `hd_content` int(11) DEFAULT 1,
  `image_version` varchar(350) DEFAULT NULL,
  `last_change_status` int(11) DEFAULT NULL,
  `last_start` int(11) DEFAULT NULL,
  `last_active` int(11) DEFAULT NULL,
  `keep_alive` int(11) DEFAULT NULL,
  `playback_limit` int(11) DEFAULT 3,
  `screensaver_delay` int(11) DEFAULT 10,
  `stb_type` varchar(20) DEFAULT NULL,
  `sn` varchar(255) DEFAULT NULL,
  `last_watchdog` int(50) DEFAULT NULL,
  `created` int(11) DEFAULT NULL,
  `country` varchar(5) DEFAULT NULL,
  `plasma_saving` int(11) DEFAULT 0,
  `ts_enabled` int(11) DEFAULT 0,
  `ts_enable_icon` int(11) DEFAULT 1,
  `ts_path` varchar(35) DEFAULT NULL,
  `ts_max_length` int(11) DEFAULT 3600,
  `ts_buffer_use` varchar(15) DEFAULT 'cyclic',
  `ts_action_on_exit` varchar(20) DEFAULT 'no_save',
  `ts_delay` varchar(20) DEFAULT 'on_pause',
  `video_clock` varchar(10) DEFAULT 'Off',
  `rtsp_type` int(11) DEFAULT 4,
  `rtsp_flags` int(11) DEFAULT 0,
  `stb_lang` varchar(15) DEFAULT 'en',
  `display_menu_after_loading` int(11) DEFAULT 1,
  `record_max_length` int(11) DEFAULT 180,
  `plasma_saving_timeout` int(11) DEFAULT 600,
  `now_playing_link_id` int(11) DEFAULT NULL,
  `now_playing_streamer_id` int(11) DEFAULT NULL,
  `device_id` varchar(255) DEFAULT NULL,
  `device_id2` varchar(255) DEFAULT NULL,
  `hw_version` varchar(255) DEFAULT NULL,
  `parent_password` varchar(20) DEFAULT '0000',
  `spdif_mode` int(11) DEFAULT 1,
  `show_after_loading` varchar(60) DEFAULT 'main_menu',
  `play_in_preview_by_ok` int(11) DEFAULT 1,
  `hdmi_event_reaction` int(11) DEFAULT 1,
  `mag_player` varchar(20) DEFAULT 'ffmpeg',
  `play_in_preview_only_by_ok` varchar(10) DEFAULT 'true',
  `watchdog_timeout` int(11) DEFAULT NULL,
  `fav_channels` mediumtext DEFAULT NULL,
  `tv_archive_continued` mediumtext DEFAULT NULL,
  `tv_channel_default_aspect` varchar(255) DEFAULT 'fit',
  `last_itv_id` int(11) DEFAULT 0,
  `units` varchar(20) DEFAULT 'metric',
  `token` varchar(32) DEFAULT NULL,
  `lock_device` tinyint(4) DEFAULT 1,
  `lock_user_agent` tinyint(1) NOT NULL DEFAULT 0,
  `allowed_user_agents` mediumtext DEFAULT NULL,
  `last_user_agent` varchar(1024) DEFAULT NULL,
  `theme_type` tinyint(1) DEFAULT 0,
  `mac_filter` varchar(50) DEFAULT NULL,
  PRIMARY KEY (`mag_id`),
  KEY `user_id` (`user_id`),
  KEY `mac` (`mac`),
  FULLTEXT KEY `search` (`mac_filter`,`ip`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `mag_events`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `mag_events` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `status` tinyint(3) DEFAULT 0,
  `mag_device_id` int(11) DEFAULT NULL,
  `event` varchar(20) DEFAULT NULL,
  `need_confirm` tinyint(3) DEFAULT 0,
  `msg` mediumtext DEFAULT NULL,
  `reboot_after_ok` tinyint(3) DEFAULT 0,
  `auto_hide_timeout` tinyint(3) DEFAULT 0,
  `send_time` int(50) DEFAULT NULL,
  `additional_services_on` tinyint(3) DEFAULT 1,
  `anec` tinyint(3) DEFAULT 0,
  `vclub` tinyint(3) DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `status` (`status`),
  KEY `mag_device_id` (`mag_device_id`),
  KEY `event` (`event`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `mag_logs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `mag_logs` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `mag_id` int(11) DEFAULT NULL,
  `action` varchar(255) DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `mag_id` (`mag_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `migrations`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `migrations` (
  `id` int(10) unsigned NOT NULL AUTO_INCREMENT,
  `migration` varchar(255) NOT NULL,
  `applied_at` timestamp NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`),
  UNIQUE KEY `migration` (`migration`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `mysql_syslog`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `mysql_syslog` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `type` varchar(50) DEFAULT NULL,
  `error` longtext DEFAULT NULL,
  `username` varchar(64) DEFAULT NULL,
  `ip` varchar(64) DEFAULT NULL,
  `database` varchar(64) DEFAULT NULL,
  `date` int(11) DEFAULT NULL,
  `server_id` tinyint(4) DEFAULT 1,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ondemand_check`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `ondemand_check` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `stream_id` int(11) DEFAULT NULL,
  `server_id` int(11) DEFAULT NULL,
  `status` int(1) DEFAULT NULL,
  `source_id` int(4) DEFAULT NULL,
  `source_url` varchar(1024) DEFAULT NULL,
  `video_codec` varchar(50) DEFAULT NULL,
  `audio_codec` varchar(50) DEFAULT NULL,
  `resolution` varchar(50) DEFAULT NULL,
  `response` int(11) DEFAULT NULL,
  `fps` int(11) DEFAULT NULL,
  `errors` mediumtext DEFAULT NULL,
  `date` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`) USING BTREE,
  KEY `date` (`date`) USING BTREE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `output_devices`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `output_devices` (
  `device_id` int(11) NOT NULL AUTO_INCREMENT,
  `device_name` varchar(255) DEFAULT NULL,
  `device_key` varchar(255) DEFAULT NULL,
  `device_filename` varchar(255) DEFAULT NULL,
  `device_header` mediumtext DEFAULT NULL,
  `device_conf` mediumtext DEFAULT NULL,
  `device_footer` mediumtext DEFAULT NULL,
  `default_output` int(11) DEFAULT 0,
  `copy_text` mediumtext DEFAULT NULL,
  PRIMARY KEY (`device_id`),
  KEY `device_key` (`device_key`),
  KEY `default_output` (`default_output`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `output_formats`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `output_formats` (
  `access_output_id` int(11) NOT NULL AUTO_INCREMENT,
  `output_name` varchar(255) DEFAULT NULL,
  `output_key` varchar(255) DEFAULT NULL,
  `output_ext` varchar(255) DEFAULT NULL,
  PRIMARY KEY (`access_output_id`),
  KEY `output_key` (`output_key`),
  KEY `output_ext` (`output_ext`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `panel_logs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `panel_logs` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `type` varchar(50) NOT NULL DEFAULT 'pdo',
  `log_message` longtext DEFAULT NULL,
  `log_extra` longtext DEFAULT NULL,
  `line` int(11) DEFAULT NULL,
  `date` int(11) DEFAULT NULL,
  `sent` tinyint(1) NOT NULL DEFAULT 0,
  `server_id` int(11) DEFAULT NULL,
  `unique` varchar(32) DEFAULT NULL,
  `file` varchar(255) DEFAULT NULL,
  `env` varchar(32) NOT NULL DEFAULT 'cli',
  `version` varchar(30) DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `panel_stats`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `panel_stats` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `type` varchar(16) DEFAULT NULL,
  `time` int(16) DEFAULT 0,
  `count` float DEFAULT 0,
  `server_id` int(16) DEFAULT 0,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `profiles`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `profiles` (
  `profile_id` int(11) NOT NULL AUTO_INCREMENT,
  `profile_name` varchar(255) DEFAULT NULL,
  `profile_options` mediumtext DEFAULT NULL,
  PRIMARY KEY (`profile_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `providers`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `providers` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `name` varchar(128) DEFAULT NULL,
  `ip` varchar(128) DEFAULT NULL,
  `port` int(5) DEFAULT 80,
  `username` varchar(128) DEFAULT NULL,
  `password` varchar(128) DEFAULT NULL,
  `data` mediumtext DEFAULT NULL,
  `last_changed` int(11) DEFAULT NULL,
  `legacy` tinyint(1) DEFAULT 0,
  `enabled` tinyint(1) DEFAULT 1,
  `status` tinyint(1) DEFAULT 0,
  `ssl` tinyint(1) DEFAULT 0,
  `hls` tinyint(1) DEFAULT 0,
  PRIMARY KEY (`id`) USING BTREE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `providers_streams`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `providers_streams` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `provider_id` int(11) DEFAULT NULL,
  `stream_id` int(11) DEFAULT NULL,
  `category_id` mediumtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL,
  `category_array` mediumtext DEFAULT NULL,
  `stream_display_name` mediumtext CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci DEFAULT NULL,
  `stream_icon` mediumtext DEFAULT NULL,
  `channel_id` varchar(255) DEFAULT NULL,
  `added` int(11) DEFAULT NULL,
  `modified` int(11) DEFAULT NULL,
  `type` varchar(16) DEFAULT 'live',
  PRIMARY KEY (`id`) USING BTREE,
  KEY `channel_id` (`channel_id`) USING BTREE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `queue`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `queue` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `type` varchar(32) DEFAULT NULL,
  `server_id` int(11) DEFAULT NULL,
  `stream_id` int(11) DEFAULT NULL,
  `pid` int(11) DEFAULT NULL,
  `added` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`) USING BTREE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `recordings`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `recordings` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `stream_id` int(11) DEFAULT NULL,
  `created_id` int(11) DEFAULT NULL,
  `category_id` longtext DEFAULT NULL,
  `bouquets` longtext DEFAULT NULL,
  `title` mediumtext DEFAULT NULL,
  `description` mediumtext DEFAULT NULL,
  `stream_icon` mediumtext DEFAULT NULL,
  `start` int(11) DEFAULT NULL,
  `end` int(11) DEFAULT NULL,
  `source_id` int(11) DEFAULT NULL,
  `archive` int(11) DEFAULT NULL,
  `status` tinyint(1) DEFAULT 0,
  PRIMARY KEY (`id`) USING BTREE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `rtmp_ips`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `rtmp_ips` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `ip` varchar(255) DEFAULT NULL,
  `password` varchar(128) DEFAULT NULL,
  `notes` mediumtext DEFAULT NULL,
  `push` tinyint(1) DEFAULT NULL,
  `pull` tinyint(1) DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `ip` (`ip`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `servers`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `servers` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `server_type` int(1) DEFAULT 0,
  `xc_vm_version` varchar(50) DEFAULT NULL,
  `server_name` varchar(255) DEFAULT NULL,
  `domain_name` mediumtext DEFAULT NULL,
  `server_ip` varchar(255) DEFAULT NULL,
  `private_ip` varchar(255) DEFAULT NULL,
  `is_main` int(16) DEFAULT 0,
  `enabled` int(16) DEFAULT 1,
  `parent_id` text DEFAULT NULL,
  `http_broadcast_port` int(11) DEFAULT 80,
  `https_broadcast_port` int(11) DEFAULT 443,
  `http_ports_add` mediumtext DEFAULT NULL,
  `https_ports_add` mediumtext DEFAULT NULL,
  `total_clients` int(11) DEFAULT 250,
  `network_interface` varchar(255) DEFAULT 'eth0',
  `status` tinyint(4) DEFAULT -1,
  `enable_geoip` int(11) DEFAULT 0,
  `geoip_countries` mediumtext DEFAULT NULL,
  `last_check_ago` int(11) DEFAULT 0,
  `server_hardware` mediumtext DEFAULT NULL,
  `total_services` int(11) DEFAULT 3,
  `persistent_connections` tinyint(4) DEFAULT 0,
  `rtmp_port` int(11) DEFAULT 8880,
  `geoip_type` varchar(13) DEFAULT 'low_priority',
  `isp_names` mediumtext DEFAULT NULL,
  `isp_type` varchar(13) DEFAULT 'low_priority',
  `enable_isp` tinyint(4) DEFAULT 0,
  `network_guaranteed_speed` int(11) DEFAULT 1000,
  `timeshift_only` tinyint(4) DEFAULT 0,
  `whitelist_ips` mediumtext DEFAULT NULL,
  `watchdog_data` mediumtext DEFAULT NULL,
  `video_devices` mediumtext DEFAULT NULL,
  `audio_devices` mediumtext DEFAULT NULL,
  `gpu_info` mediumtext DEFAULT NULL,
  `interfaces` mediumtext DEFAULT NULL,
  `random_ip` tinyint(4) DEFAULT 0,
  `enable_proxy` tinyint(4) DEFAULT 0,
  `enable_https` tinyint(4) DEFAULT 0,
  `certbot_renew` tinyint(4) DEFAULT 0,
  `certbot_ssl` mediumtext DEFAULT NULL,
  `uuid` varchar(256) DEFAULT NULL,
  `use_disk` tinyint(1) DEFAULT 0,
  `last_status` tinyint(4) DEFAULT 1,
  `time_offset` int(11) DEFAULT 0,
  `ping` int(11) DEFAULT 0,
  `requests_per_second` int(11) DEFAULT 0,
  `php_pids` longtext DEFAULT NULL,
  `connections` int(16) DEFAULT 0,
  `users` int(16) DEFAULT 0,
  `remote_status` tinyint(1) DEFAULT 1,
  `governors` mediumtext DEFAULT NULL,
  `governor` varchar(512) DEFAULT NULL,
  `sysctl` mediumtext DEFAULT NULL,
  `order` int(11) DEFAULT NULL,
  `enable_gzip` tinyint(1) DEFAULT 0,
  `limit_requests` int(11) DEFAULT 0,
  `limit_burst` int(11) DEFAULT 0,
  `ssh_hostkey_sha1` char(40) DEFAULT NULL,
  `viewer_key_fp` char(16) DEFAULT NULL,
  `relay_seal` tinyint(1) NOT NULL DEFAULT 0,
  `proxy_key_gen` int(11) NOT NULL DEFAULT 0,
  `proxy_signed` tinyint(1) NOT NULL DEFAULT 0,
  `serve_only` tinyint(1) NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `total_clients` (`total_clients`),
  KEY `status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `servers_stats`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `servers_stats` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `server_id` int(11) DEFAULT 0,
  `connections` int(11) DEFAULT 0,
  `streams` int(11) DEFAULT 0,
  `users` int(11) DEFAULT 0,
  `cpu` float DEFAULT 0,
  `cpu_cores` int(11) DEFAULT 0,
  `cpu_avg` float DEFAULT 0,
  `total_mem` int(11) DEFAULT 0,
  `total_mem_free` int(11) DEFAULT 0,
  `total_mem_used` int(11) DEFAULT 0,
  `total_mem_used_percent` float DEFAULT 0,
  `total_disk_space` bigint(20) DEFAULT 0,
  `uptime` varchar(255) DEFAULT NULL,
  `total_running_streams` int(11) DEFAULT 0,
  `bytes_sent` bigint(20) DEFAULT 0,
  `bytes_received` bigint(20) DEFAULT 0,
  `bytes_sent_total` bigint(128) DEFAULT 0,
  `bytes_received_total` bigint(128) DEFAULT 0,
  `cpu_load_average` float DEFAULT 0,
  `gpu_info` mediumtext DEFAULT NULL,
  `iostat_info` mediumtext DEFAULT NULL,
  `time` int(16) DEFAULT 0,
  `total_users` int(11) DEFAULT 0,
  PRIMARY KEY (`id`) USING BTREE,
  KEY `time` (`time`) USING BTREE,
  KEY `server_time` (`server_id`,`time`) USING BTREE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `settings`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `settings` (
  `id` int(11) NOT NULL,
  `server_name` mediumtext DEFAULT NULL,
  `default_timezone` varchar(255) DEFAULT 'Europe/London',
  `allowed_stb_types` mediumtext DEFAULT NULL,
  `client_prebuffer` int(11) DEFAULT 30,
  `split_clients` varchar(255) DEFAULT 'equal',
  `stream_max_analyze` int(11) DEFAULT 5000000,
  `show_not_on_air_video` tinyint(4) DEFAULT 1,
  `not_on_air_video_path` mediumtext DEFAULT NULL,
  `show_banned_video` tinyint(4) DEFAULT 1,
  `banned_video_path` mediumtext DEFAULT NULL,
  `show_expired_video` tinyint(4) DEFAULT 1,
  `expired_video_path` mediumtext DEFAULT NULL,
  `show_expiring_video` tinyint(4) DEFAULT 1,
  `expiring_video_path` mediumtext DEFAULT NULL,
  `mag_container` varchar(255) DEFAULT 'ts',
  `api_container` varchar(255) DEFAULT 'ts',
  `probesize` int(11) DEFAULT 5000000,
  `allowed_ips_admin` mediumtext DEFAULT NULL,
  `block_svp` tinyint(4) DEFAULT 1,
  `allow_countries` mediumtext DEFAULT NULL,
  `user_auto_kick_hours` int(11) DEFAULT 4,
  `disallow_empty_user_agents` tinyint(4) DEFAULT 1,
  `show_all_category_mag` tinyint(4) DEFAULT 1,
  `flood_limit` int(11) DEFAULT 40,
  `flood_ips_exclude` mediumtext DEFAULT NULL,
  `magscan_settings` mediumtext DEFAULT NULL,
  `flood_seconds` int(11) DEFAULT 2,
  `vod_bitrate_plus` int(11) DEFAULT 60,
  `read_buffer_size` int(11) DEFAULT 8192,
  `seg_time` int(3) DEFAULT 6,
  `seg_list_size` int(3) DEFAULT 6,
  `tv_channel_default_aspect` varchar(255) DEFAULT 'fit',
  `playback_limit` int(11) DEFAULT 4,
  `show_tv_channel_logo` tinyint(4) DEFAULT 1,
  `show_channel_logo_in_preview` tinyint(4) DEFAULT 1,
  `enable_connection_problem_indication` tinyint(4) DEFAULT 1,
  `vod_limit_perc` int(11) DEFAULT 150,
  `allowed_stb_types_for_local_recording` mediumtext DEFAULT NULL,
  `stalker_theme` varchar(255) DEFAULT 'digital',
  `rtmp_random` tinyint(4) DEFAULT 1,
  `api_ips` mediumtext DEFAULT NULL,
  `api_legacy_keys` tinyint(1) DEFAULT 0,
  `shared_mount_prefixes` mediumtext DEFAULT NULL,
  `use_buffer` tinyint(4) DEFAULT 0,
  `restreamer_prebuffer` tinyint(4) DEFAULT 0,
  `audio_restart_loss` tinyint(4) DEFAULT 0,
  `stalker_lock_images` mediumtext DEFAULT NULL,
  `channel_number_type` varchar(25) DEFAULT 'bouquet',
  `stb_change_pass` tinyint(4) DEFAULT 0,
  `enable_debug_stalker` tinyint(4) DEFAULT 0,
  `online_capacity_interval` smallint(6) DEFAULT 10,
  `always_enabled_subtitles` tinyint(4) DEFAULT 1,
  `test_download_url` varchar(255) DEFAULT 'https://speed.hetzner.de/100MB.bin',
  `api_pass` varchar(255) DEFAULT NULL,
  `message_of_day` mediumtext DEFAULT NULL,
  `enable_isp_lock` tinyint(4) DEFAULT 1,
  `show_isps` tinyint(4) DEFAULT 1,
  `save_closed_connection` tinyint(4) DEFAULT 1,
  `client_logs_save` tinyint(4) DEFAULT 1,
  `case_sensitive_line` tinyint(4) DEFAULT 1,
  `county_override_1st` tinyint(4) DEFAULT 0,
  `disallow_2nd_ip_con` tinyint(4) DEFAULT 0,
  `split_by` varchar(255) DEFAULT 'con',
  `use_mdomain_in_lists` tinyint(4) DEFAULT 1,
  `priority_backup` tinyint(4) DEFAULT 1,
  `tmdb_api_key` mediumtext DEFAULT NULL,
  `mag_security` tinyint(4) DEFAULT 1,
  `hls_accelerator` tinyint(1) DEFAULT 1,
  `backups_pid` int(5) DEFAULT 0,
  `backups_to_keep` int(5) DEFAULT 0,
  `cc_time` int(10) DEFAULT 0,
  `dashboard_stats` tinyint(1) DEFAULT 1,
  `default_entries` int(5) DEFAULT 50,
  `disable_trial` tinyint(1) DEFAULT 0,
  `download_images` tinyint(1) DEFAULT 1,
  `dropbox_keep` tinyint(1) DEFAULT 0,
  `dropbox_remote` tinyint(1) DEFAULT 0,
  `ip_logout` tinyint(1) DEFAULT 1,
  `last_backup` int(10) DEFAULT 0,
  `login_flood` tinyint(1) DEFAULT 15,
  `recaptcha_enable` tinyint(1) DEFAULT 0,
  `reseller_restrictions` tinyint(1) DEFAULT 0,
  `stats_pid` int(5) DEFAULT 0,
  `tmdb_pid` int(5) DEFAULT 0,
  `watch_pid` int(5) DEFAULT 0,
  `automatic_backups` varchar(16) DEFAULT 'off',
  `dropbox_token` varchar(1800) DEFAULT '',
  `recaptcha_v2_secret_key` varchar(256) DEFAULT '',
  `recaptcha_v2_site_key` varchar(256) DEFAULT '',
  `tmdb_language` varchar(16) DEFAULT '',
  `release_parser` varchar(16) DEFAULT 'python',
  `language` varchar(16) DEFAULT 'en',
  `encrypt_hls` tinyint(1) DEFAULT 0,
  `disable_ts` tinyint(1) DEFAULT 0,
  `disable_ts_allow_restream` tinyint(1) DEFAULT 0,
  `disable_hls` tinyint(1) DEFAULT 0,
  `disable_hls_allow_restream` tinyint(1) DEFAULT 0,
  `disable_rtmp` tinyint(1) DEFAULT 1,
  `disable_rtmp_allow_restream` tinyint(1) DEFAULT 0,
  `date_format` varchar(16) DEFAULT 'Y-m-d',
  `datetime_format` varchar(16) DEFAULT 'Y-m-d H:i:s',
  `streams_grouped` tinyint(1) DEFAULT 1,
  `disable_player_api` tinyint(1) DEFAULT 0,
  `disable_playlist` tinyint(1) DEFAULT 0,
  `disable_playlist_ministra` tinyint(1) NOT NULL DEFAULT 0,
  `disable_xmltv` tinyint(1) DEFAULT 0,
  `disable_enigma2` tinyint(1) DEFAULT 1,
  `disable_ministra` tinyint(1) DEFAULT 0,
  `api_redirect` tinyint(1) DEFAULT 0,
  `movie_year_append` tinyint(1) DEFAULT 0,
  `log_clear` int(11) DEFAULT 31,
  `cleanup` tinyint(1) DEFAULT 1,
  `fingerprint_max` int(11) DEFAULT 25,
  `bruteforce_mac_attempts` tinyint(4) DEFAULT 5,
  `bruteforce_username_attempts` tinyint(4) DEFAULT 10,
  `bruteforce_frequency` int(11) DEFAULT 300,
  `auto_update_lbs` tinyint(4) DEFAULT 1,
  `update_version` varchar(50) DEFAULT NULL,
  `dashboard_display_alt` tinyint(4) DEFAULT 1,
  `dashboard_map` tinyint(4) DEFAULT 1,
  `cpu_limit` tinyint(4) DEFAULT 0,
  `mem_limit` int(11) DEFAULT 0,
  `detect_restream_servers` tinyint(1) DEFAULT 1,
  `detect_restream_block_user` tinyint(1) DEFAULT 0,
  `detect_restream_block_ip` tinyint(1) DEFAULT 0,
  `detect_restream_ports` varchar(1024) DEFAULT '[25461,25550,31210]',
  `cloudflare` tinyint(1) DEFAULT 0,
  `js_navigate` tinyint(1) DEFAULT 1,
  `encrypt_playlist` tinyint(1) DEFAULT 1,
  `encrypt_playlist_restreamer` tinyint(1) DEFAULT 1,
  `stream_logs_save` tinyint(1) DEFAULT 1,
  `restrict_same_ip` tinyint(1) DEFAULT 1,
  `show_tickets` tinyint(1) DEFAULT 1,
  `percentage_match` tinyint(1) DEFAULT 80,
  `thread_count` int(11) DEFAULT 4,
  `scan_seconds` int(11) DEFAULT 86400,
  `verify_host` tinyint(4) DEFAULT 1,
  `max_genres` tinyint(4) DEFAULT 3,
  `legacy_get` tinyint(4) DEFAULT 0,
  `legacy_xmltv` tinyint(4) DEFAULT 0,
  `mag_disable_ssl` tinyint(4) DEFAULT 0,
  `hide_failures` tinyint(4) DEFAULT 0,
  `hide_active_codes` tinyint(1) NOT NULL DEFAULT 0,
  `legacy_panel_api` tinyint(4) DEFAULT 0,
  `connection_loop_per` tinyint(4) DEFAULT 0,
  `connection_loop_count` tinyint(4) DEFAULT 0,
  `api_probe` tinyint(4) DEFAULT 1,
  `max_simultaneous_downloads` tinyint(4) DEFAULT 2,
  `restart_php_fpm` tinyint(4) DEFAULT 1,
  `cache_playlists` int(11) DEFAULT 0,
  `send_xc_vm_header` int(11) DEFAULT 1,
  `request_prebuffer` int(11) DEFAULT 1,
  `debug_show_errors` tinyint(4) DEFAULT 0,
  `block_streaming_servers` tinyint(4) DEFAULT 0,
  `block_proxies` tinyint(4) DEFAULT 0,
  `ip_subnet_match` tinyint(4) DEFAULT 0,
  `last_cache` int(11) DEFAULT 0,
  `last_cache_taken` int(11) DEFAULT 0,
  `ministra_allow_blank` int(11) DEFAULT 0,
  `enable_cache` tinyint(4) DEFAULT 1,
  `legacy_mag_auth` tinyint(4) DEFAULT 0,
  `ignore_invalid_users` tinyint(4) DEFAULT 0,
  `on_demand_instant_off` tinyint(4) DEFAULT 0,
  `on_demand_instant_off_grace` int(11) DEFAULT 30,
  `on_demand_failure_exit` tinyint(4) DEFAULT 0,
  `on_demand_wait_time` tinyint(4) DEFAULT 20,
  `playlist_from_mysql` tinyint(4) DEFAULT 0,
  `show_images` tinyint(4) DEFAULT 1,
  `kill_rogue_ffmpeg` tinyint(4) DEFAULT 1,
  `monitor_connection_status` tinyint(4) DEFAULT 1,
  `stream_fail_sleep` tinyint(4) DEFAULT 10,
  `custom_ip_header` varchar(256) DEFAULT '',
  `send_protection_headers` tinyint(4) DEFAULT 0,
  `send_altsvc_header` tinyint(4) DEFAULT 0,
  `send_server_header` varchar(256) DEFAULT '',
  `send_unique_header` varchar(256) DEFAULT '',
  `send_unique_header_domain` varchar(256) DEFAULT '',
  `max_items` int(11) DEFAULT 0,
  `restrict_playlists` tinyint(4) DEFAULT 1,
  `mag_legacy_redirect` tinyint(4) DEFAULT 0,
  `save_login_logs` tinyint(4) DEFAULT 1,
  `save_restart_logs` tinyint(4) DEFAULT 1,
  `keep_activity` int(11) DEFAULT 0,
  `keep_client` int(11) DEFAULT 0,
  `keep_login` int(11) DEFAULT 0,
  `keep_errors` int(11) DEFAULT 0,
  `keep_restarts` int(11) DEFAULT 0,
  `keep_syslog` int(11) DEFAULT 0,
  `maintenance_mode` tinyint(1) DEFAULT 0,
  `maintenance_until` int(11) DEFAULT 0,
  `maintenance_message` varchar(255) DEFAULT NULL,
  `metrics_token` varchar(64) DEFAULT NULL,
  `reminders_days` varchar(64) DEFAULT '7,3,1',
  `reminders_email` tinyint(1) DEFAULT 0,
  `reminders_mag` tinyint(1) DEFAULT 0,
  `reminders_webhook` tinyint(1) DEFAULT 0,
  `reminders_message` varchar(255) DEFAULT NULL,
  `reminders_telegram` int(11) DEFAULT 0,
  `backup_verify` text DEFAULT NULL,
  `ignore_keyframes` int(11) DEFAULT 0,
  `seg_delete_threshold` int(11) DEFAULT 4,
  `fails_per_time` int(11) DEFAULT 86400,
  `thread_count_movie` tinyint(3) DEFAULT 5,
  `thread_count_show` tinyint(3) DEFAULT 1,
  `redirect_timeout` tinyint(1) DEFAULT 5,
  `create_expiration` tinyint(3) DEFAULT 5,
  `redis_handler` tinyint(1) DEFAULT 0,
  `redis_password` varchar(512) DEFAULT '',
  `force_epg_timezone` tinyint(1) DEFAULT 0,
  `check_vod` tinyint(1) DEFAULT 0,
  `max_encode_movies` int(11) DEFAULT 10,
  `max_encode_cc` int(11) DEFAULT 1,
  `queue_loop` int(11) DEFAULT 5,
  `cache_thread_count` int(4) DEFAULT 4,
  `cache_changes` tinyint(1) DEFAULT 1,
  `player_blur` tinyint(1) DEFAULT 0,
  `player_opacity` tinyint(1) DEFAULT 10,
  `player_allow_playlist` tinyint(1) DEFAULT 1,
  `player_allow_bouquet` tinyint(1) DEFAULT 1,
  `player_hide_incompatible` tinyint(1) DEFAULT 0,
  `player_allow_hevc` tinyint(1) DEFAULT 0,
  `read_native_hls` tinyint(1) DEFAULT 1,
  `keep_protocol` tinyint(1) DEFAULT 0,
  `ffmpeg_cpu` varchar(8) DEFAULT '4.0',
  `ffmpeg_gpu` varchar(8) DEFAULT '4.0',
  `header_stats` tinyint(1) DEFAULT 1,
  `mag_keep_extension` tinyint(1) DEFAULT 1,
  `show_connected_video` tinyint(1) DEFAULT 1,
  `connected_video_path` mediumtext DEFAULT NULL,
  `disallow_2nd_ip_max` int(11) DEFAULT 1,
  `probesize_ondemand` int(11) DEFAULT 256000,
  `ffmpeg_warnings` int(11) DEFAULT 1,
  `vod_sort_newest` tinyint(1) DEFAULT 0,
  `mag_message` mediumtext DEFAULT NULL,
  `mag_default_type` tinyint(1) DEFAULT 0,
  `fps_delay` int(11) DEFAULT 600,
  `fps_check_type` tinyint(1) DEFAULT 1,
  `show_category_duplicates` tinyint(1) DEFAULT 0,
  `probe_extra_wait` int(11) DEFAULT 10,
  `restream_deny_unauthorised` tinyint(1) DEFAULT 1,
  `extract_subtitles` tinyint(1) DEFAULT 0,
  `reseller_ssl_domain` tinyint(1) DEFAULT 1,
  `disable_xmltv_restreamer` tinyint(1) DEFAULT 0,
  `disable_playlist_restreamer` tinyint(1) DEFAULT 0,
  `mag_load_all_channels` tinyint(1) DEFAULT 0,
  `segment_wait_time` int(11) DEFAULT 20,
  `total_users` int(11) DEFAULT 0,
  `dts_legacy_ffmpeg` tinyint(1) DEFAULT 0,
  `allow_cdn_access` tinyint(1) DEFAULT 0,
  `disable_mag_token` tinyint(1) DEFAULT 0,
  `ondemand_balance_equal` tinyint(1) DEFAULT 0,
  `update_data` mediumtext DEFAULT NULL,
  `dashboard_status` tinyint(1) DEFAULT 1,
  `on_demand_checker` tinyint(1) DEFAULT 0,
  `on_demand_scan_time` int(16) DEFAULT 3600,
  `on_demand_max_probe` int(16) DEFAULT 5,
  `on_demand_scan_keep` int(16) DEFAULT 604800,
  `parse_type` varchar(12) DEFAULT 'ptn',
  `fallback_parser` tinyint(1) DEFAULT 0,
  `alternative_titles` tinyint(1) DEFAULT 0,
  `tmdb_episode_by_title` tinyint(1) DEFAULT 0,
  `search_items` int(3) DEFAULT 20,
  `enable_search` tinyint(4) DEFAULT 1,
  `modal_edit` tinyint(1) DEFAULT 1,
  `group_buttons` tinyint(1) DEFAULT 1,
  `license` varchar(32) DEFAULT NULL,
  `stop_failures` tinyint(3) DEFAULT 3,
  `restreamer_bypass_proxy` tinyint(1) DEFAULT 0,
  `mysql_sleep_kill` int(11) DEFAULT 21600,
  `reissues` mediumtext DEFAULT NULL,
  `status_uuid` varchar(512) DEFAULT NULL,
  `live_streaming_pass` varchar(512) DEFAULT NULL,
  `update_channel_main` varchar(12) DEFAULT 'stable',
  `update_channel_bin` varchar(12) DEFAULT 'stable',
  `update_channel_fanout` varchar(12) DEFAULT 'stable',
  `update_channel` varchar(12) DEFAULT 'stable',
  `platform_api_key` varchar(128) DEFAULT NULL,
  `maxmind_account_id` varchar(20) DEFAULT NULL,
  `maxmind_license_key` varchar(64) DEFAULT NULL,
  `maxmind_editions` mediumtext DEFAULT NULL,
  `threshold_cpu` tinyint(3) DEFAULT 67,
  `threshold_mem` tinyint(3) DEFAULT 67,
  `threshold_disk` tinyint(3) DEFAULT 67,
  `threshold_network` tinyint(3) DEFAULT 67,
  `threshold_clients` tinyint(3) DEFAULT 67,
  `auth_flood_seconds` int(11) DEFAULT 10,
  `auth_flood_limit` int(11) DEFAULT 30,
  `auth_flood_sleep` int(11) DEFAULT 1,
  `auto_unban_ip` tinyint(1) DEFAULT 0,
  `ban_duration_value` int(11) DEFAULT 24,
  `ban_duration_unit` varchar(10) DEFAULT 'hours',
  `php_loopback` tinyint(1) DEFAULT 1,
  `fanout_hls_window` int(11) DEFAULT 6,
  `fanout_grace_sec` int(11) DEFAULT 10,
  `fanout_write_timeout_sec` int(11) DEFAULT 15,
  `fanout_chunk_bytes` int(11) DEFAULT 12032,
  `fanout_max_gop_bytes` int(11) DEFAULT 10528000,
  `fanout_source_insecure` tinyint(1) DEFAULT 0,
  `fanout_default_prebuffer_sec` int(11) DEFAULT 0,
  `fanout_idle_buffer_grace_sec` int(11) DEFAULT 30,
  `fanout_idle_buffer_ratio` decimal(3,2) DEFAULT 0.50,
  `fanout_source_backend` varchar(8) DEFAULT 'auto',
  `fanout_supervise` tinyint(1) DEFAULT 1,
  `fanout_debug` varchar(128) DEFAULT '',
  `fanout_enabled` tinyint(1) DEFAULT 1,
  `cluster_api_enabled` tinyint(1) DEFAULT 0,
  `cluster_api_port` int(11) DEFAULT 0,
  `cluster_main_host` varchar(255) DEFAULT '',
  `cluster_transport` varchar(16) DEFAULT 'auto',
  `lb_token_rotation_min` int(11) DEFAULT 60,
  `lb_revocation_mode` varchar(16) DEFAULT 'graceful',
  `lb_partition_tolerance_h` int(11) DEFAULT 12,
  `lb_fence_drain_min` int(11) DEFAULT 10,
  `lb_telemetry_interval_sec` int(11) DEFAULT 2,
  `cluster_offline_after_sec` int(11) DEFAULT 30,
  `cluster_orphan_conn_ttl_sec` int(11) DEFAULT 120,
  `lb_offline_admission` varchar(8) DEFAULT 'local',
  `cluster_kill_on_line_disable` tinyint(1) DEFAULT 1,
  `cluster_conn_binding` varchar(8) DEFAULT 'observe',
  `cluster_ingest_concurrency` int(11) DEFAULT 6,
  `lb_new_node_mode` varchar(16) DEFAULT 'legacy',
  `lb_scan_roots` varchar(1024) DEFAULT '["/home","/mnt","/media"]',
  `servers_stats_retention_days` int(11) DEFAULT 30,
  `cluster_audit_retention_days` int(11) DEFAULT 30,
  `cluster_policy_ver` int(11) DEFAULT 1,
  `cluster_legacy_ports` varchar(255) DEFAULT '',
  `cluster_legacy_urls` mediumtext DEFAULT NULL,
  `lb_binary_canary_server` int(11) DEFAULT 0,
  `lb_binary_canary_hours` int(11) DEFAULT 24,
  `lb_release_pin` varchar(32) DEFAULT '',
  `gateway_mode` varchar(32) DEFAULT 'segments+playlist',
  `cluster_db_allowlist` tinyint(1) DEFAULT 1,
  `cluster_db_allowlist_extra` varchar(1024) DEFAULT '',
  `cluster_auto_mode_down_min` smallint(5) unsigned DEFAULT 0,
  `secure_stream_tokens` tinyint(1) DEFAULT 1,
  `dashboard_alerts` tinyint(1) NOT NULL DEFAULT 1,
  `dashboard_alerts_count` smallint(5) unsigned NOT NULL DEFAULT 4,
  `dashboard_alert_history` tinyint(1) NOT NULL DEFAULT 1,
  `dashboard_alert_history_count` smallint(5) unsigned NOT NULL DEFAULT 20,
  `disable_table_responsive` tinyint(1) DEFAULT 0,
  `lb_lease_fence` tinyint(1) DEFAULT 0,
  `lb_digest_nonce_required` tinyint(1) DEFAULT 0,
  `login_design` varchar(16) NOT NULL DEFAULT 'classic',
  `diagnostics_panel_logs` tinyint(1) NOT NULL DEFAULT 1,
  `vod_imdb_enabled` tinyint(1) NOT NULL DEFAULT 0,
  `vod_subtitles_enabled` tinyint(1) NOT NULL DEFAULT 0,
  `vod_metadata_source` varchar(32) NOT NULL DEFAULT 'tmdb_imdb',
  `vod_subtitle_providers` text DEFAULT NULL,
  `vod_subtitle_languages` text DEFAULT NULL,
  `vod_title_overrides` text DEFAULT NULL,
  `vod_omdb_api_key` varchar(1024) NOT NULL DEFAULT '',
  `vod_opensubtitles_api_key` varchar(1024) NOT NULL DEFAULT '',
  `vod_subdl_api_key` varchar(1024) NOT NULL DEFAULT '',
  `vod_titlovi_username` varchar(1024) NOT NULL DEFAULT '',
  `vod_titlovi_password` varchar(1024) NOT NULL DEFAULT ''
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `signals`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `signals` (
  `signal_id` int(11) NOT NULL AUTO_INCREMENT,
  `pid` int(11) DEFAULT NULL,
  `server_id` int(11) DEFAULT NULL,
  `rtmp` tinyint(4) DEFAULT 0,
  `time` int(11) DEFAULT NULL,
  `custom_data` mediumtext DEFAULT NULL,
  `cache` tinyint(4) DEFAULT 0,
  PRIMARY KEY (`signal_id`),
  KEY `server_id` (`server_id`),
  KEY `time` (`time`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `streams`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `streams` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `type` int(11) DEFAULT NULL,
  `category_id` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL,
  `stream_display_name` mediumtext CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci DEFAULT NULL,
  `stream_source` mediumtext CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci DEFAULT NULL,
  `stream_icon` mediumtext DEFAULT NULL,
  `notes` mediumtext CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci DEFAULT NULL,
  `enable_transcode` tinyint(4) DEFAULT 0,
  `transcode_attributes` mediumtext DEFAULT NULL,
  `custom_ffmpeg` mediumtext DEFAULT NULL,
  `movie_properties` mediumtext DEFAULT NULL,
  `movie_subtitles` mediumtext DEFAULT NULL,
  `read_native` tinyint(4) DEFAULT 1,
  `target_container` text DEFAULT NULL,
  `stream_all` tinyint(4) DEFAULT 0,
  `remove_subtitles` tinyint(4) DEFAULT 0,
  `custom_sid` varchar(150) DEFAULT NULL,
  `epg_id` int(11) DEFAULT NULL,
  `channel_id` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci DEFAULT NULL,
  `epg_lang` varchar(255) DEFAULT NULL,
  `order` int(11) DEFAULT 0,
  `auto_restart` mediumtext DEFAULT NULL,
  `transcode_profile_id` int(11) DEFAULT 0,
  `gen_timestamps` tinyint(4) DEFAULT 1,
  `added` int(11) DEFAULT NULL,
  `series_no` int(11) DEFAULT 0,
  `direct_source` tinyint(4) DEFAULT 0,
  `tv_archive_duration` int(11) DEFAULT 0,
  `tv_archive_server_id` int(11) DEFAULT 0,
  `tv_archive_pid` int(11) DEFAULT 0,
  `vframes_server_id` int(11) DEFAULT 0,
  `vframes_pid` int(11) DEFAULT 0,
  `movie_symlink` tinyint(4) DEFAULT 0,
  `rtmp_output` tinyint(4) DEFAULT 0,
  `allow_record` tinyint(4) DEFAULT 0,
  `probesize_ondemand` int(11) DEFAULT 128000,
  `custom_map` mediumtext DEFAULT NULL,
  `external_push` mediumtext DEFAULT NULL,
  `delay_minutes` int(11) DEFAULT 0,
  `tmdb_language` varchar(64) DEFAULT NULL,
  `llod` tinyint(4) DEFAULT 0,
  `year` int(4) DEFAULT NULL,
  `rating` float NOT NULL DEFAULT 0,
  `plex_uuid` varchar(256) DEFAULT '',
  `uuid` varchar(32) DEFAULT NULL,
  `epg_offset` int(11) DEFAULT 0,
  `updated` timestamp NULL DEFAULT current_timestamp() ON UPDATE current_timestamp(),
  `similar` mediumtext DEFAULT NULL,
  `tmdb_id` int(11) DEFAULT NULL,
  `adaptive_link` mediumtext DEFAULT NULL,
  `title_sync` varchar(64) DEFAULT NULL,
  `fps_restart` tinyint(1) DEFAULT 0,
  `fps_threshold` int(11) DEFAULT 90,
  `direct_proxy` tinyint(1) DEFAULT 0,
  `force_ffmpeg` tinyint(1) DEFAULT 0,
  `import_source_hash` char(64) CHARACTER SET ascii COLLATE ascii_bin DEFAULT NULL,
  `epg_bindings` mediumtext DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `vod_import_source` (`type`,`import_source_hash`),
  KEY `type` (`type`),
  KEY `enable_transcode` (`enable_transcode`),
  KEY `read_native` (`read_native`),
  KEY `epg_id` (`epg_id`),
  KEY `channel_id` (`channel_id`),
  KEY `transcode_profile_id` (`transcode_profile_id`),
  KEY `order` (`order`),
  KEY `direct_source` (`direct_source`),
  KEY `rtmp_output` (`rtmp_output`),
  KEY `uuid` (`uuid`),
  FULLTEXT KEY `search` (`stream_display_name`,`stream_source`,`notes`,`channel_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `streams_arguments`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `streams_arguments` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `argument_cat` varchar(255) DEFAULT NULL,
  `argument_name` varchar(255) DEFAULT NULL,
  `argument_description` mediumtext DEFAULT NULL,
  `argument_wprotocol` varchar(255) DEFAULT NULL,
  `argument_key` varchar(255) DEFAULT NULL,
  `argument_cmd` varchar(255) DEFAULT NULL,
  `argument_type` varchar(255) DEFAULT NULL,
  `argument_default_value` varchar(255) DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `streams_categories`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `streams_categories` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `category_type` varchar(255) DEFAULT NULL,
  `category_name` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci DEFAULT NULL,
  `parent_id` int(11) DEFAULT 0,
  `cat_order` int(11) DEFAULT 0,
  `is_adult` int(1) DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `category_type` (`category_type`),
  KEY `cat_order` (`cat_order`),
  KEY `parent_id` (`parent_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `streams_episodes`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `streams_episodes` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `season_num` int(11) DEFAULT NULL,
  `episode_num` int(11) DEFAULT NULL,
  `series_id` int(11) DEFAULT NULL,
  `stream_id` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `season_num` (`season_num`),
  KEY `series_id` (`series_id`),
  KEY `stream_id` (`stream_id`),
  KEY `episode_num` (`episode_num`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `streams_errors`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `streams_errors` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `stream_id` int(11) DEFAULT NULL,
  `server_id` int(11) DEFAULT NULL,
  `date` int(11) DEFAULT NULL,
  `error` varchar(500) DEFAULT NULL,
  PRIMARY KEY (`id`) USING BTREE,
  KEY `stream_id` (`stream_id`) USING BTREE,
  KEY `server_id` (`server_id`) USING BTREE,
  KEY `date` (`date`) USING BTREE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `streams_logs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `streams_logs` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `stream_id` int(11) DEFAULT NULL,
  `server_id` int(11) DEFAULT NULL,
  `action` varchar(500) DEFAULT NULL,
  `source` varchar(1024) DEFAULT NULL,
  `date` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `stream_id` (`stream_id`),
  KEY `date` (`date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `streams_options`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `streams_options` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `stream_id` int(11) DEFAULT NULL,
  `argument_id` int(11) DEFAULT NULL,
  `value` text DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `stream_id` (`stream_id`),
  KEY `argument_id` (`argument_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `streams_series`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `streams_series` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `title` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci DEFAULT NULL,
  `category_id` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL,
  `cover` varchar(255) DEFAULT NULL,
  `cover_big` varchar(255) DEFAULT NULL,
  `genre` varchar(255) DEFAULT NULL,
  `plot` mediumtext CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci DEFAULT NULL,
  `cast` mediumtext CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci DEFAULT NULL,
  `rating` int(11) DEFAULT NULL,
  `director` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci DEFAULT NULL,
  `release_date` varchar(255) DEFAULT NULL,
  `last_modified` int(11) DEFAULT NULL,
  `tmdb_id` int(11) DEFAULT NULL,
  `seasons` mediumtext DEFAULT NULL,
  `episode_run_time` int(11) DEFAULT 0,
  `backdrop_path` mediumtext DEFAULT NULL,
  `youtube_trailer` mediumtext DEFAULT NULL,
  `tmdb_language` varchar(50) DEFAULT NULL,
  `year` int(4) DEFAULT NULL,
  `plex_uuid` varchar(256) DEFAULT '',
  `similar` mediumtext DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `last_modified` (`last_modified`),
  FULLTEXT KEY `search` (`title`,`plot`,`cast`,`director`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `streams_servers`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `streams_servers` (
  `server_stream_id` int(11) NOT NULL AUTO_INCREMENT,
  `stream_id` int(11) DEFAULT NULL,
  `server_id` int(11) DEFAULT NULL,
  `parent_id` int(11) DEFAULT NULL,
  `pid` int(11) DEFAULT NULL,
  `to_analyze` tinyint(4) DEFAULT 0,
  `stream_status` int(11) DEFAULT 0,
  `stream_started` int(11) DEFAULT NULL,
  `stream_info` mediumtext DEFAULT NULL,
  `monitor_pid` int(11) DEFAULT NULL,
  `aes_pid` int(11) DEFAULT NULL,
  `current_source` mediumtext DEFAULT NULL,
  `bitrate` int(11) DEFAULT NULL,
  `progress_info` mediumtext DEFAULT NULL,
  `cc_info` mediumtext DEFAULT NULL,
  `on_demand` tinyint(4) DEFAULT 0,
  `delay_pid` int(11) DEFAULT NULL,
  `delay_available_at` int(11) DEFAULT NULL,
  `pids_create_channel` mediumtext DEFAULT NULL,
  `cchannel_rsources` mediumtext DEFAULT NULL,
  `updated` timestamp NULL DEFAULT current_timestamp() ON UPDATE current_timestamp(),
  `compatible` tinyint(1) DEFAULT 0,
  `audio_codec` varchar(64) DEFAULT NULL,
  `video_codec` varchar(64) DEFAULT NULL,
  `resolution` int(5) DEFAULT NULL,
  `ondemand_check` int(16) DEFAULT NULL,
  PRIMARY KEY (`server_stream_id`),
  UNIQUE KEY `stream_id_2` (`stream_id`,`server_id`),
  KEY `stream_id` (`stream_id`),
  KEY `pid` (`pid`),
  KEY `server_id` (`server_id`),
  KEY `stream_status` (`stream_status`),
  KEY `stream_started` (`stream_started`),
  KEY `parent_id` (`parent_id`),
  KEY `to_analyze` (`to_analyze`),
  KEY `idx_server_ondemand_pid` (`server_id`,`on_demand`,`pid`),
  KEY `idx_parent_pid_monitor` (`parent_id`,`pid`,`monitor_pid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `streams_stats`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `streams_stats` (
  `id` int(16) NOT NULL AUTO_INCREMENT,
  `stream_id` int(16) DEFAULT 0,
  `rank` int(16) DEFAULT 0,
  `time` int(16) DEFAULT 0,
  `connections` int(16) DEFAULT 0,
  `users` int(16) DEFAULT 0,
  `type` varchar(16) DEFAULT NULL,
  `dateadded` timestamp NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`) USING BTREE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `streams_types`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `streams_types` (
  `type_id` int(11) NOT NULL AUTO_INCREMENT,
  `type_name` varchar(255) DEFAULT NULL,
  `type_key` varchar(255) DEFAULT NULL,
  `type_output` varchar(255) DEFAULT NULL,
  `live` tinyint(4) DEFAULT NULL,
  PRIMARY KEY (`type_id`),
  KEY `type_key` (`type_key`),
  KEY `type_output` (`type_output`),
  KEY `live` (`live`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `syskill_log`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `syskill_log` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `process` varchar(16) DEFAULT NULL,
  `pid` int(11) DEFAULT NULL,
  `cpu` float DEFAULT NULL,
  `mem` int(11) DEFAULT NULL,
  `reason` varchar(256) DEFAULT NULL,
  `command` mediumtext DEFAULT NULL,
  `date` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`) USING BTREE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `telegram_chats`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `telegram_chats` (
  `username` varchar(64) NOT NULL,
  `chat_id` varchar(32) NOT NULL,
  `updated` int(11) DEFAULT NULL,
  PRIMARY KEY (`username`),
  KEY `chat_id` (`chat_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `tickets`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `tickets` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `member_id` int(11) DEFAULT NULL,
  `title` varchar(255) DEFAULT NULL,
  `status` int(11) DEFAULT 1,
  `admin_read` tinyint(4) DEFAULT 0,
  `user_read` tinyint(4) DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `member_id` (`member_id`),
  KEY `status` (`status`),
  KEY `admin_read` (`admin_read`),
  KEY `user_read` (`user_read`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `tickets_replies`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `tickets_replies` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `ticket_id` int(11) DEFAULT NULL,
  `admin_reply` tinyint(4) DEFAULT NULL,
  `message` mediumtext DEFAULT NULL,
  `date` int(11) DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `ticket_id` (`ticket_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `users`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `users` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `username` varchar(50) DEFAULT NULL,
  `password` varchar(255) DEFAULT NULL,
  `email` varchar(255) DEFAULT NULL,
  `ip` varchar(255) DEFAULT NULL,
  `date_registered` int(11) DEFAULT NULL,
  `last_login` int(11) DEFAULT NULL,
  `member_group_id` int(11) DEFAULT NULL,
  `credits` decimal(16,4) DEFAULT 0.0000,
  `notes` mediumtext DEFAULT NULL,
  `status` tinyint(2) DEFAULT 1,
  `reseller_dns` mediumtext DEFAULT NULL,
  `owner_id` int(11) DEFAULT 0,
  `override_packages` text DEFAULT NULL,
  `allowed_bouquets` text DEFAULT NULL,
  `can_set_forced_country` tinyint(1) NOT NULL DEFAULT 0,
  `hue` varchar(50) DEFAULT NULL,
  `theme` int(1) DEFAULT 0,
  `ui_prefs` text DEFAULT NULL,
  `timezone` varchar(255) DEFAULT NULL,
  `api_key` varchar(64) DEFAULT NULL,
  `lang` varchar(50) DEFAULT 'en',
  PRIMARY KEY (`id`),
  UNIQUE KEY `username` (`username`),
  KEY `member_group_id` (`member_group_id`),
  KEY `password` (`password`),
  FULLTEXT KEY `search` (`username`,`email`,`ip`,`notes`,`reseller_dns`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `users_2fa`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `users_2fa` (
  `user_id` int(11) NOT NULL,
  `secret` varchar(64) NOT NULL,
  `recovery` text DEFAULT NULL,
  `last_step` int(11) NOT NULL DEFAULT 0,
  `created` int(11) DEFAULT NULL,
  PRIMARY KEY (`user_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `users_credits_logs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `users_credits_logs` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `target_id` int(11) DEFAULT NULL,
  `admin_id` int(11) DEFAULT NULL,
  `amount` decimal(16,4) DEFAULT NULL,
  `date` int(11) DEFAULT NULL,
  `reason` mediumtext DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `target_id` (`target_id`),
  KEY `admin_id` (`admin_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_general_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `users_groups`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `users_groups` (
  `group_id` int(11) NOT NULL AUTO_INCREMENT,
  `group_name` mediumtext DEFAULT NULL,
  `is_admin` tinyint(4) DEFAULT 0,
  `is_reseller` tinyint(4) DEFAULT NULL,
  `total_allowed_gen_trials` int(11) DEFAULT 0,
  `total_allowed_gen_in` varchar(255) DEFAULT NULL,
  `delete_users` tinyint(4) DEFAULT 0,
  `allowed_pages` mediumtext DEFAULT NULL,
  `can_delete` tinyint(4) DEFAULT 1,
  `create_sub_resellers` tinyint(4) DEFAULT 0,
  `create_sub_resellers_price` decimal(16,4) DEFAULT 0.0000,
  `reseller_client_connection_logs` tinyint(4) DEFAULT 1,
  `can_view_vod` tinyint(4) DEFAULT 1,
  `allow_download` tinyint(4) DEFAULT 1,
  `minimum_trial_credits` int(16) DEFAULT 1,
  `allow_restrictions` tinyint(4) DEFAULT 1,
  `allow_change_username` tinyint(4) DEFAULT 1,
  `allow_change_password` tinyint(4) DEFAULT 1,
  `minimum_username_length` int(16) DEFAULT 8,
  `minimum_password_length` int(16) DEFAULT 8,
  `allow_change_bouquets` tinyint(1) DEFAULT 0,
  `require_2fa` tinyint(1) DEFAULT 0,
  `notice_html` mediumtext DEFAULT NULL,
  `subresellers` mediumtext DEFAULT NULL,
  PRIMARY KEY (`group_id`),
  KEY `is_admin` (`is_admin`),
  KEY `is_reseller` (`is_reseller`),
  KEY `can_delete` (`can_delete`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `users_logs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `users_logs` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `owner` int(11) DEFAULT NULL,
  `type` varchar(255) DEFAULT NULL,
  `action` varchar(255) DEFAULT NULL,
  `log_id` int(11) DEFAULT NULL,
  `package_id` int(11) DEFAULT NULL,
  `cost` double DEFAULT NULL,
  `credits_after` double DEFAULT NULL,
  `date` int(30) DEFAULT NULL,
  `deleted_info` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `owner_date` (`owner`,`date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `users_packages`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `users_packages` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `package_name` varchar(255) DEFAULT NULL,
  `is_addon` tinyint(4) DEFAULT 0,
  `is_trial` tinyint(4) DEFAULT 0,
  `is_official` tinyint(4) DEFAULT 0,
  `trial_credits` decimal(16,4) DEFAULT 0.0000,
  `official_credits` decimal(16,4) DEFAULT 0.0000,
  `trial_duration` int(11) DEFAULT 0,
  `trial_duration_in` varchar(255) DEFAULT NULL,
  `official_duration` int(11) DEFAULT 0,
  `official_duration_in` varchar(255) DEFAULT NULL,
  `groups` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL,
  `bouquets` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL,
  `addon_packages` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL,
  `is_line` tinyint(4) DEFAULT 0,
  `is_mag` tinyint(4) DEFAULT 0,
  `is_e2` tinyint(4) DEFAULT 0,
  `is_restreamer` tinyint(4) DEFAULT 0,
  `is_isplock` tinyint(4) DEFAULT 0,
  `output_formats` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL,
  `max_connections` int(11) DEFAULT 1,
  `force_server_id` int(11) DEFAULT 0,
  `forced_country` varchar(2) DEFAULT NULL,
  `lock_device` tinyint(4) DEFAULT 1,
  `check_compatible` tinyint(4) DEFAULT 1,
  `preserve_bouquets_on_renewal` tinyint(4) NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `is_trial` (`is_trial`),
  KEY `is_official` (`is_official`),
  KEY `can_gen_mag` (`is_mag`) USING BTREE,
  KEY `can_gen_e2` (`is_e2`) USING BTREE,
  KEY `is_line` (`is_line`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `vod_import_logs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `vod_import_logs` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `type` int(1) NOT NULL,
  `server_id` int(11) NOT NULL,
  `filename` varchar(4096) NOT NULL,
  `title` varchar(1024) DEFAULT NULL,
  `status` int(1) NOT NULL,
  `stream_id` int(11) NOT NULL DEFAULT 0,
  `payload` longtext DEFAULT NULL,
  `dateadded` timestamp NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`),
  KEY `server_id` (`server_id`),
  KEY `type` (`type`),
  KEY `status` (`status`),
  KEY `dateadded` (`dateadded`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `watch_categories`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `watch_categories` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `type` int(1) DEFAULT 0,
  `genre_id` int(8) DEFAULT 0,
  `genre` varchar(64) DEFAULT NULL,
  `category_id` int(8) DEFAULT 0,
  `bouquets` varchar(4096) DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `watch_folders`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `watch_folders` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `type` varchar(32) DEFAULT NULL,
  `directory` varchar(2048) DEFAULT NULL,
  `rclone_dir` varchar(2048) DEFAULT NULL,
  `server_id` int(8) DEFAULT 0,
  `category_id` int(8) DEFAULT 0,
  `bouquets` varchar(4096) DEFAULT '[]',
  `last_run` int(32) DEFAULT 0,
  `active` int(1) DEFAULT 1,
  `delete_missing` tinyint(1) DEFAULT 0,
  `disable_tmdb` int(1) DEFAULT 0,
  `ignore_no_match` int(1) DEFAULT 0,
  `auto_subtitles` int(1) DEFAULT 0,
  `fb_bouquets` varchar(4096) DEFAULT '[]',
  `fb_category_id` int(8) DEFAULT 0,
  `allowed_extensions` varchar(4096) DEFAULT '[]',
  `language` varchar(32) DEFAULT NULL,
  `read_native` tinyint(4) DEFAULT 0,
  `movie_symlink` tinyint(4) DEFAULT 0,
  `auto_encode` tinyint(4) DEFAULT 1,
  `ffprobe_input` tinyint(4) DEFAULT 1,
  `transcode_profile_id` int(11) DEFAULT 0,
  `auto_upgrade` tinyint(4) DEFAULT 0,
  `fallback_title` tinyint(4) DEFAULT 0,
  `plex_ip` varchar(128) DEFAULT NULL,
  `plex_port` int(5) DEFAULT 0,
  `plex_username` varchar(256) DEFAULT NULL,
  `plex_password` varchar(256) DEFAULT NULL,
  `plex_libraries` mediumtext DEFAULT NULL,
  `scan_missing` tinyint(4) DEFAULT 0,
  `extract_metadata` tinyint(4) DEFAULT 0,
  `store_categories` tinyint(1) DEFAULT 0,
  `duplicate_tmdb` tinyint(1) DEFAULT 0,
  `check_tmdb` tinyint(1) DEFAULT 1,
  `remove_subtitles` tinyint(1) DEFAULT 0,
  `target_container` varchar(64) DEFAULT NULL,
  `server_add` varchar(512) DEFAULT NULL,
  `direct_proxy` tinyint(1) DEFAULT 0,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `watch_logs`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `watch_logs` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `type` int(1) DEFAULT 0,
  `server_id` int(8) DEFAULT 0,
  `filename` varchar(4096) DEFAULT NULL,
  `title` varchar(1024) DEFAULT NULL,
  `status` int(1) DEFAULT 0,
  `stream_id` int(8) DEFAULT 0,
  `dateadded` timestamp NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `watch_refresh`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!40101 SET character_set_client = utf8mb4 */;
CREATE TABLE `watch_refresh` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `type` int(1) DEFAULT 0,
  `stream_id` int(16) DEFAULT 0,
  `status` int(8) DEFAULT 0,
  `dateadded` timestamp NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
/*!40103 SET TIME_ZONE=@OLD_TIME_ZONE */;

/*!40101 SET SQL_MODE=@OLD_SQL_MODE */;
/*!40014 SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS */;
/*!40014 SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS */;
/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
/*M!100616 SET NOTE_VERBOSITY=@OLD_NOTE_VERBOSITY */;

