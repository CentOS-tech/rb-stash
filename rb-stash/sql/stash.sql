-- m23_containerstash_all_nodelimiter.sql
-- Samma funktionalitet som tidigare, men utan DELIMITER/BEGIN/END.
-- Detta fungerar i princip i alla SQL-klienter/importers (även de som inte stödjer DELIMITER).

-- ==========================
-- TABLE
-- ==========================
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
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- ==========================
-- TRIGGERS (AUTO HASH SYNC) - NO DELIMITER NEEDED
-- ==========================
DROP TRIGGER IF EXISTS `m23_container_stashes_bi_hash`;
DROP TRIGGER IF EXISTS `m23_container_stashes_bu_hash`;

-- Vid INSERT: om password_plain är satt -> räkna hash automatiskt
CREATE TRIGGER `m23_container_stashes_bi_hash`
BEFORE INSERT ON `m23_container_stashes`
FOR EACH ROW
SET NEW.password_hash =
  IF(NEW.password_plain IS NOT NULL AND NEW.password_plain <> '',
     SHA2(NEW.password_plain, 256),
     NEW.password_hash);

-- Vid UPDATE: om password_plain ändras -> uppdatera hash automatiskt
CREATE TRIGGER `m23_container_stashes_bu_hash`
BEFORE UPDATE ON `m23_container_stashes`
FOR EACH ROW
SET NEW.password_hash =
  IF(NEW.password_plain IS NOT NULL
     AND NEW.password_plain <> ''
     AND (OLD.password_plain IS NULL OR NEW.password_plain <> OLD.password_plain),
     SHA2(NEW.password_plain, 256),
     NEW.password_hash);

-- ==========================
-- VALFRITT: ENGÅNGSSYNK
-- ==========================
-- Kör detta EN gång om du redan har data och vill säkerställa att hash matchar password_plain.
-- UPDATE m23_container_stashes
-- SET password_hash = SHA2(password_plain, 256)
-- WHERE password_plain IS NOT NULL AND password_plain <> '';
