CREATE TABLE IF NOT EXISTS `m23_container_stashes` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `stash` VARCHAR(64) NOT NULL,
  `owner_personnummer` VARCHAR(64) NOT NULL,
  `password_plain` VARCHAR(255) DEFAULT NULL,
  `password_hash` CHAR(64) NOT NULL,
  `model` VARCHAR(64) NOT NULL,
  `x` DOUBLE NOT NULL,
  `y` DOUBLE NOT NULL,
  `z` DOUBLE NOT NULL,
  `heading` FLOAT NOT NULL DEFAULT 0,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `stash` (`stash`),
  KEY `owner_personnummer` (`owner_personnummer`)
);

-- Tips: ändra lösenord i DB (för id = 1):
-- UPDATE m23_container_stashes
-- SET password_plain = 'nytt',
--     password_hash = SHA2('nytt', 256)
-- WHERE id = 1;
