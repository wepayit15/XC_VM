ALTER TABLE `lines` ADD COLUMN IF NOT EXISTS `allowed_countries` varchar(1024) COLLATE utf8_unicode_ci DEFAULT NULL AFTER `forced_country`;
