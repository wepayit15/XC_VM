<?php

namespace XcVm\Core\Compat;

use XcVm\Core\Cluster\ClusterSettings;
use XcVm\Core\Cluster\Crypto\Enc;
use XcVm\Core\Cluster\Crypto\PanelSig;
use XcVm\Core\Cluster\Crypto\Seal;
use XcVm\Domain\Cluster\ClusterClock;

/**
 * XC_DM: the cluster half of `xcvm_core` (ADR-002, API version 1), in open PHP.
 *
 * The panel's open code (Core/Cluster/Crypto/ClusterCrypto) asks the core for
 * everything that needs the cluster root: the root itself, node tokens and
 * their session keys, panel signatures, leases, the revocation floors, sealing
 * to this machine and opening pre-token bodies. Vateron ships that half in a
 * closed Rust extension tied to its licence; this class provides the same
 * contract with no licence, no licence server and no network access.
 *
 * Wire formats follow the shared test vectors (tests/Support/cluster_*.json,
 * which `xcvm_core` generates from its Rust and its Go agent must also pass):
 * the token message and MAC, the cluster key (HKDF of PRK over the binding B),
 * the token document (its keys in their order), SEAL of the signed document to
 * the agent's per-epoch key, the four session keys and the Ed25519 panel
 * signature over PanelSig::input(). OpenClusterCoreTest checks them byte for
 * byte. What only this core reads back (the root, epoch records, the floors,
 * the disaster-recovery bundle) is XC_DM's own format.
 *
 * In Vateron's core, B binds the cluster to a licence (activation key). This
 * build has no licence: B is 16 random bytes made with the root, and token
 * issue is always open ('licensed' => true in info()). XC_VM::license_valid()
 * stays false, so nothing else behind Vateron's licence is switched on.
 *
 * Files (<config>/cluster/core/, mode 0600, owner of <config>/cluster/):
 *   machine.key  32 random bytes: the key that seals to this machine
 *   root.enc     the cluster root (panel signing seed, PRK, B, panel box key), sealed to the machine
 *   floors.json  the revocation floors {node_uuid: {gen, min_epoch}}
 *
 * @license AGPL-3.0 https://www.gnu.org/licenses/agpl-3.0.html
 */
final class OpenClusterCore {
	public const API = 1;

	public const VERSION = 'xcdm-open-1';

	/** A lease never runs past this (ADR-002, "Lease"). */
	public const MAX_LEASE_SEC = 26 * 3600;

	public const MAX_TOLERANCE_H = 24;

	/** Purposes the panel may open with the panel box key (pre-token bodies). */
	private const SEALED_PURPOSES = ['enrol', 'enrol_code', 'rekey'];

	/** The disaster-recovery bundle: magic, version. */
	private const DR_MAGIC = 'XDMDR';

	private static string $rLastError = '';

	/** @var array<string, string>|null the root, once read */
	private static ?array $rRoot = null;

	/** @var array<string, mixed>|null cluster_commands.json */
	private static ?array $rRegistry = null;

	// ───────────────────────────────────────────────────────────── paths, files

	public static function dir(): string {
		$rConfig = getenv('XCVM_CONFIG_DIR');
		if (!is_string($rConfig) || $rConfig === '') {
			$rConfig = '/home/xc_vm/config';
		}
		return rtrim($rConfig, '/') . '/cluster/core/';
	}

	/** Write a file atomically, 0600, owned as the directory it is in. */
	private static function writeFile(string $rPath, string $rData): bool {
		$rDir = dirname($rPath);
		if (!is_dir($rDir) && !@mkdir($rDir, 0700, true)) {
			return false;
		}
		$rTmp = $rPath . '.' . bin2hex(random_bytes(4)) . '.tmp';
		$rOld = umask(0077);
		$rOk = @file_put_contents($rTmp, $rData) === strlen($rData);
		umask($rOld);
		if (!$rOk) {
			@unlink($rTmp);
			return false;
		}
		@chmod($rTmp, 0600);
		// A root shell (cluster:init, the installer) leaves the files to the
		// panel's user: the owner of the config directory (two levels up from
		// cluster/core/), which the web workers run as.
		$rConfig = dirname(self::dir(), 2);
		$rOwner = @fileowner($rConfig);
		$rGroup = @filegroup($rConfig);
		if (function_exists('posix_geteuid') && posix_geteuid() === 0 && is_int($rOwner) && $rOwner > 0) {
			foreach ([dirname(self::dir()), rtrim(self::dir(), '/'), $rTmp] as $rOwned) {
				@chown($rOwned, $rOwner);
				if (is_int($rGroup)) {
					@chgrp($rOwned, $rGroup);
				}
			}
		}
		return @rename($rTmp, $rPath);
	}

	private static function machineKey(bool $rCreate): ?string {
		$rPath = self::dir() . 'machine.key';
		$rKey = @file_get_contents($rPath);
		if (is_string($rKey) && strlen($rKey) === 32) {
			return $rKey;
		}
		if (!$rCreate) {
			return null;
		}
		$rKey = random_bytes(32);
		return self::writeFile($rPath, $rKey) ? $rKey : null;
	}

	private static function fail(string $rReason): bool {
		self::$rLastError = $rReason;
		return false;
	}

	/** The cluster clock on MAIN; plain time on a load balancer, which ships without it. */
	private static function now(): int {
		return class_exists(ClusterClock::class) ? ClusterClock::now() : time();
	}

	public static function lastError(): ?string {
		return self::$rLastError === '' ? null : self::$rLastError;
	}

	// ─────────────────────────────────────────────────────── machine sealing

	/** AES-256-GCM under a key derived from machine.key; the purpose and context are bound. */
	private static function sealMachine(string $rPurpose, string $rData, string $rContext): ?string {
		$rKey = self::machineKey(true);
		if ($rKey === null) {
			return null;
		}
		$rNonce = random_bytes(12);
		$rTag = '';
		$rCipher = openssl_encrypt($rData, 'aes-256-gcm', hash_hkdf('sha256', $rKey, 32, 'xcdm/local/v1'), OPENSSL_RAW_DATA, $rNonce, $rTag, $rPurpose . "\0" . $rContext, 16);
		return $rCipher === false ? null : 'xl1' . $rNonce . $rCipher . $rTag;
	}

	private static function openMachine(string $rPurpose, string $rBlob, string $rContext): ?string {
		$rKey = self::machineKey(false);
		if ($rKey === null || strlen($rBlob) < 3 + 12 + 16 || substr($rBlob, 0, 3) !== 'xl1') {
			return null;
		}
		$rPlain = openssl_decrypt(substr($rBlob, 15, -16), 'aes-256-gcm', hash_hkdf('sha256', $rKey, 32, 'xcdm/local/v1'), OPENSSL_RAW_DATA, substr($rBlob, 3, 12), substr($rBlob, -16), $rPurpose . "\0" . $rContext);
		return $rPlain === false ? null : $rPlain;
	}

	/** `cluster_seal_local`: purposes from PHP are namespaced `php:`, as the extension's. */
	public static function sealLocal(string $rPurpose, string $rData, string $rContext = ''): string|false {
		$rBlob = self::sealMachine('php:' . $rPurpose, $rData, $rContext);
		return $rBlob ?? self::fail('SEAL');
	}

	public static function openLocal(string $rPurpose, string $rBlob, string $rContext = ''): string|false {
		$rPlain = self::openMachine('php:' . $rPurpose, $rBlob, $rContext);
		return $rPlain ?? self::fail('SEAL');
	}

	// ──────────────────────────────────────────────────────────────── the root

	/** @return array{seed: string, prk: string, b: string, box_sk: string, created: int}|null */
	private static function root(): ?array {
		if (self::$rRoot !== null) {
			return self::$rRoot;
		}
		$rBlob = @file_get_contents(self::dir() . 'root.enc');
		if (!is_string($rBlob)) {
			self::$rLastError = 'NOT_INITIALISED';
			return null;
		}
		$rJson = self::openMachine('core:root', $rBlob, '');
		$rRoot = $rJson === null ? null : json_decode($rJson, true);
		if (!is_array($rRoot) || !isset($rRoot['seed'], $rRoot['prk'], $rRoot['b'], $rRoot['box_sk'])) {
			self::$rLastError = 'ROOT_UNREADABLE';
			return null;
		}
		$rOut = ['seed' => (string) hex2bin($rRoot['seed']), 'prk' => (string) hex2bin($rRoot['prk']), 'b' => (string) hex2bin($rRoot['b']), 'box_sk' => (string) hex2bin($rRoot['box_sk']), 'created' => (int) ($rRoot['created'] ?? 0)];
		if (strlen($rOut['seed']) !== 32 || strlen($rOut['prk']) !== 32 || strlen($rOut['b']) !== 16 || strlen($rOut['box_sk']) !== 32) {
			self::$rLastError = 'ROOT_UNREADABLE';
			return null;
		}
		return self::$rRoot = $rOut;
	}

	private static function saveRoot(array $rRoot): bool {
		$rJson = (string) json_encode(['v' => 1, 'seed' => bin2hex($rRoot['seed']), 'prk' => bin2hex($rRoot['prk']), 'b' => bin2hex($rRoot['b']), 'box_sk' => bin2hex($rRoot['box_sk']), 'created' => (int) $rRoot['created']]);
		$rBlob = self::sealMachine('core:root', $rJson, '');
		if ($rBlob === null || !self::writeFile(self::dir() . 'root.enc', $rBlob)) {
			return false;
		}
		self::$rRoot = $rRoot;
		return true;
	}

	/** @return array{panel_sign_pub: string, panel_box_pub: string, panel_fp: string, kid: string} */
	private static function panelKeys(array $rRoot): array {
		$rPub = sodium_crypto_sign_publickey(sodium_crypto_sign_seed_keypair($rRoot['seed']));
		return ['panel_sign_pub' => $rPub, 'panel_box_pub' => sodium_crypto_scalarmult_base($rRoot['box_sk']), 'panel_fp' => hash('sha256', $rPub, true), 'kid' => bin2hex(substr($rRoot['b'], 0, 4))];
	}

	/** `cluster_info`: never refuses. */
	public static function info(): array {
		// pin: false: the open core packs no XCVT pin (cluster_pack), so MAIN offers
		// none (CorePins::supported); a node's lease is judged from its agent's file.
		$rOut = ['api' => self::API, 'ext_version' => self::VERSION, 'licensed' => true, 'open' => true, 'pin' => false, 'kid' => '', 'clock_ok' => true, 'initialised' => false];
		$rRoot = self::root();
		if ($rRoot === null) {
			$rOut['root_error'] = self::$rLastError === 'ROOT_UNREADABLE' ? 'ROOT_UNREADABLE' : 'NOT_INITIALISED';
			return $rOut;
		}
		$rKeys = self::panelKeys($rRoot);
		return array_merge($rOut, ['initialised' => true, 'kid' => $rKeys['kid'], 'panel_sign_pub' => $rKeys['panel_sign_pub'], 'panel_box_pub' => $rKeys['panel_box_pub'], 'panel_fp' => $rKeys['panel_fp']]);
	}

	/** `cluster_init`: create the root once (idempotent); an unreadable root is never replaced. */
	public static function init(): array|false {
		$rCreated = false;
		if (self::root() === null) {
			if (self::$rLastError === 'ROOT_UNREADABLE') {
				return self::fail('ROOT_UNREADABLE');
			}
			if (!self::saveRoot(['seed' => random_bytes(32), 'prk' => random_bytes(32), 'b' => random_bytes(16), 'box_sk' => random_bytes(32), 'created' => time()])) {
				return self::fail('IO');
			}
			$rCreated = true;
		}
		$rKeys = self::panelKeys((array) self::root());
		return ['created' => $rCreated, 'panel_sign_pub' => $rKeys['panel_sign_pub'], 'panel_box_pub' => $rKeys['panel_box_pub'], 'panel_fp' => $rKeys['panel_fp']];
	}

	// ──────────────────────────────────────────────────── the cryptography (pure)

	/** CK_B = HKDF-SHA256(PRK, info "xcvm/cluster/v1", salt B). */
	public static function clusterKey(string $rPrk, string $rB): string {
		return hash_hkdf('sha256', $rPrk, 32, 'xcvm/cluster/v1', $rB);
	}

	public static function tokenMsg(string $rUuid, int $rSid, int $rGen, string $rNodeSignPub, int $rEpoch, int $rNbf, int $rExp, string $rZ): string {
		return 'xcvm-node-token' . "\x01" . Enc::lp($rUuid) . Enc::u64($rSid) . Enc::u64($rGen)
			. hash('sha256', $rNodeSignPub, true) . Enc::u64($rEpoch) . Enc::u64($rNbf) . Enc::u64($rExp)
			. hash('sha256', $rZ, true);
	}

	/** @return array{mac_up: string, mac_down: string, enc_up: string, enc_down: string} */
	public static function sessionKeys(string $rT): array {
		return [
			'mac_up' => hash_hmac('sha256', 'xcvm/mac/up', $rT, true),
			'mac_down' => hash_hmac('sha256', 'xcvm/mac/down', $rT, true),
			'enc_up' => hash_hmac('sha256', 'xcvm/enc/up', $rT, true),
			'enc_down' => hash_hmac('sha256', 'xcvm/enc/down', $rT, true),
		];
	}

	public static function panelSign(string $rSeed, string $rTag, string $rPayload): string {
		$rPair = sodium_crypto_sign_seed_keypair($rSeed);
		return sodium_crypto_sign_detached(PanelSig::input($rTag, $rPayload), sodium_crypto_sign_secretkey($rPair));
	}

	/**
	 * The token chain with every random input given: the vectors drive this,
	 * tokenIssue() calls it with fresh randomness.
	 *
	 * @return array{t: string, doc: string, body: string, sealed: string, nbf: int, exp: int, refresh_at: int, grace_min: int, rotation_min: int, kid: string}
	 */
	public static function tokenChain(array $rRoot, array $rP, int $rNow, string $rExtEphSk, string $rSealEphSk, string $rSealNonce): array {
		$rRotation = ClusterSettings::clampInt('lb_token_rotation_min', (int) $rP['rotation_min']);
		$rGrace = ClusterSettings::graceMin($rRotation);
		$rNbf = $rNow - 120;
		$rExp = $rNow + ($rRotation + $rGrace) * 60;
		$rRefreshAt = $rNow + intdiv($rRotation * 60, 2);
		$rKid = bin2hex(substr($rRoot['b'], 0, 4));
		$rZ = sodium_crypto_scalarmult($rExtEphSk, (string) $rP['agent_eph_pub']);
		$rMsg = self::tokenMsg((string) $rP['node_uuid'], (int) $rP['server_id'], (int) $rP['gen'], (string) $rP['node_sign_pub'], (int) $rP['epoch'], $rNbf, $rExp, $rZ);
		$rT = hash_hmac('sha256', $rMsg, self::clusterKey($rRoot['prk'], $rRoot['b']), true);
		$rDoc = (string) json_encode([
			'v' => 1, 'typ' => 'xcvm-token', 'node_uuid' => (string) $rP['node_uuid'], 'server_id' => (int) $rP['server_id'],
			'gen' => (int) $rP['gen'], 'epoch' => (int) $rP['epoch'], 'iat' => $rNow, 'nbf' => $rNbf, 'exp' => $rExp,
			'kid' => $rKid, 'rotation_min' => $rRotation, 'grace_min' => $rGrace, 'refresh_at' => $rRefreshAt, 'token' => bin2hex($rT),
		], JSON_UNESCAPED_SLASHES);
		$rBody = Enc::u32(strlen($rDoc)) . $rDoc . self::panelSign($rRoot['seed'], 'tok', $rDoc);
		$rSealed = Seal::sealWith($rSealEphSk, $rSealNonce, (string) $rP['agent_eph_pub'], 'token', (string) $rP['node_uuid'], $rBody);
		return ['t' => $rT, 'doc' => $rDoc, 'body' => $rBody, 'sealed' => $rSealed, 'nbf' => $rNbf, 'exp' => $rExp, 'refresh_at' => $rRefreshAt, 'grace_min' => $rGrace, 'rotation_min' => $rRotation, 'kid' => $rKid];
	}

	// ──────────────────────────────────────────────────── tokens and sessions

	/** @return array<string, array{gen: int, min_epoch: int}> */
	private static function floors(): array {
		$rData = json_decode((string) @file_get_contents(self::dir() . 'floors.json'), true);
		return is_array($rData) ? $rData : [];
	}

	/** `cluster_token_issue`. */
	public static function tokenIssue(array $rP): array|false {
		$rRoot = self::root();
		if ($rRoot === null) {
			return self::fail(self::$rLastError ?: 'NOT_INITIALISED');
		}
		foreach (['node_uuid', 'server_id', 'gen', 'epoch', 'node_sign_pub', 'agent_eph_pub', 'rotation_min'] as $rKey) {
			if (!array_key_exists($rKey, $rP)) {
				return self::fail('ARG:' . $rKey);
			}
		}
		if (strlen((string) $rP['node_sign_pub']) !== 32 || strlen((string) $rP['agent_eph_pub']) !== 32) {
			return self::fail('ARG:key');
		}
		$rFloor = self::floors()[(string) $rP['node_uuid']] ?? null;
		if (is_array($rFloor) && ((int) $rP['gen'] < (int) $rFloor['gen'] || (int) $rP['epoch'] < (int) $rFloor['min_epoch'])) {
			return self::fail('REVOKED');
		}
		try {
			$rC = self::tokenChain($rRoot, $rP, self::now(), random_bytes(32), random_bytes(32), random_bytes(12));
		} catch (\Throwable) {
			return self::fail('ARG:agent_eph_pub');
		}
		$rRecord = self::sealMachine('core:epoch', (string) json_encode([
			'node_uuid' => (string) $rP['node_uuid'], 'server_id' => (int) $rP['server_id'], 'gen' => (int) $rP['gen'],
			'node_sign_pub' => bin2hex((string) $rP['node_sign_pub']), 'epoch' => (int) $rP['epoch'],
			'nbf' => $rC['nbf'], 'exp' => $rC['exp'], 't' => bin2hex($rC['t']),
		]), (string) $rP['node_uuid']);
		if ($rRecord === null) {
			return self::fail('SEAL');
		}
		return [
			'epoch_record' => $rRecord, 'token_sealed' => $rC['sealed'], 'epoch' => (int) $rP['epoch'], 'iat' => $rC['nbf'] + 120,
			'nbf' => $rC['nbf'], 'exp' => $rC['exp'], 'refresh_at' => $rC['refresh_at'], 'rotation_min' => $rC['rotation_min'],
			'grace_min' => $rC['grace_min'], 'kid' => $rC['kid'],
		];
	}

	/** `cluster_session`: the session keys of a stored epoch record, for the node the request named. */
	public static function session(string $rEpochRecord, string $rNodeUuid, bool $rHard = false): array|false {
		$rRoot = self::root();
		if ($rRoot === null) {
			return self::fail(self::$rLastError ?: 'NOT_INITIALISED');
		}
		$rJson = self::openMachine('core:epoch', $rEpochRecord, $rNodeUuid);
		$rR = $rJson === null ? null : json_decode($rJson, true);
		if (!is_array($rR) || ($rR['node_uuid'] ?? null) !== $rNodeUuid) {
			return self::fail('RECORD');
		}
		$rFloor = self::floors()[$rNodeUuid] ?? null;
		if (is_array($rFloor) && ((int) $rR['gen'] < (int) $rFloor['gen'] || (int) $rR['epoch'] < (int) $rFloor['min_epoch'])) {
			return self::fail('REVOKED');
		}
		$rNow = self::now();
		if ($rNow >= (int) $rR['exp'] || $rNow < (int) $rR['nbf']) {
			return self::fail('EXPIRED');
		}
		$rK = self::sessionKeys((string) hex2bin((string) $rR['t']));
		return [
			'node_uuid' => $rNodeUuid, 'server_id' => (int) $rR['server_id'], 'gen' => (int) $rR['gen'],
			'node_sign_pub' => (string) hex2bin((string) $rR['node_sign_pub']), 'epoch' => (int) $rR['epoch'],
			'nbf' => (int) $rR['nbf'], 'exp' => (int) $rR['exp'], 'kid' => bin2hex(substr($rRoot['b'], 0, 4)), 'licensed' => true,
			'k_mac_up' => $rK['mac_up'], 'k_mac_down' => $rK['mac_down'], 'k_enc_up' => $rK['enc_up'], 'k_enc_down' => $rK['enc_down'],
		];
	}

	/** `cluster_node_gen`: raise a node's revocation floor (never lowers it). */
	public static function nodeGen(string $rNodeUuid, int $rGen, int $rMinEpoch = 0): array|false {
		$rFloors = self::floors();
		$rOld = $rFloors[$rNodeUuid] ?? ['gen' => 0, 'min_epoch' => 0];
		$rNew = ['gen' => max((int) $rOld['gen'], $rGen), 'min_epoch' => max((int) $rOld['min_epoch'], $rMinEpoch)];
		$rFloors[$rNodeUuid] = $rNew;
		if (!self::writeFile(self::dir() . 'floors.json', (string) json_encode($rFloors))) {
			return self::fail('IO');
		}
		return $rNew;
	}

	// ──────────────────────────────────────────────────── signatures and leases

	/** @return array<string, mixed> the command registry the extension classes commands by */
	public static function commandRegistry(): array {
		return self::$rRegistry ??= (array) json_decode((string) file_get_contents(__DIR__ . '/cluster_commands.json'), true);
	}

	/** "R" (restrictive) or "G" (granting), as the extension's sign::classify; false and a RECORD:* reason when refused. */
	public static function recordClass(string $rTag, string $rPayload): string|false {
		if (!in_array($rTag, PanelSig::TAGS, true)) {
			return self::fail('TAG');
		}
		if ($rTag === 'blk') {
			return empty(json_decode($rPayload, true)['remove'] ?? null) ? 'R' : 'G';
		}
		if ($rTag !== 'cmd') {
			return in_array($rTag, PanelSig::RESTRICTIVE_TAGS, true) ? 'R' : 'G';
		}
		$rReg = self::commandRegistry();
		$rDoc = json_decode($rPayload);
		if (!$rDoc instanceof \stdClass) {
			return self::fail('RECORD:json_object');
		}
		$rCmd = get_object_vars($rDoc);
		$rType = $rCmd['type'] ?? null;
		if (!is_string($rType)) {
			return self::fail('RECORD:type');
		}
		if (!is_int($rCmd['exp'] ?? null)) {
			return self::fail('RECORD:exp');
		}
		if ((int) $rCmd['exp'] > self::now() + (int) ($rReg['max_ttl_sec'] ?? 86400)) {
			return self::fail('RECORD:exp');
		}
		if (array_key_exists('args', $rCmd) && !$rCmd['args'] instanceof \stdClass) {
			return self::fail('RECORD:args');
		}
		$rEntry = $rReg['types'][$rType] ?? null;
		$rKeys = (array) $rReg['envelope'];
		if (!empty($rEntry['action'])) {
			$rKeys[] = $rReg['action_key'];
		}
		if (array_diff(array_keys($rCmd), $rKeys) !== []) {
			return self::fail('RECORD:key');
		}
		if (!is_array($rEntry)) {
			return self::fail('RECORD:type');
		}
		$rAllowed = $rEntry['args'] ?? null;
		if (!empty($rEntry['action'])) {
			$rAction = $rCmd[$rReg['action_key']] ?? null;
			if (!is_string($rAction)) {
				return self::fail('RECORD:action');
			}
			$rAllowed = $rEntry['restrictive_actions'][$rAction] ?? null;
		}
		if (!is_array($rAllowed)) {
			return 'G';
		}
		if (isset($rCmd['args']) && array_diff(array_keys(get_object_vars($rCmd['args'])), $rAllowed) !== []) {
			return self::fail('RECORD:args');
		}
		if (isset($rEntry['job_types'])) {
			$rJobs = isset($rCmd['args']) ? ($rCmd['args']->jobs ?? null) : null;
			if (!is_array($rJobs) || $rJobs === []) {
				return self::fail('RECORD:args');
			}
			foreach ($rJobs as $rJob) {
				if (!$rJob instanceof \stdClass || array_diff(array_keys(get_object_vars($rJob)), (array) $rEntry['job_keys']) !== [] || !in_array($rJob->type ?? null, (array) $rEntry['job_types'], true)) {
					return self::fail('RECORD:args');
				}
			}
		}
		return 'R';
	}

	/** `cluster_sign`: the panel's 64-byte signature over a record it classes. */
	public static function sign(string $rTag, string $rPayload): string|false {
		$rRoot = self::root();
		if ($rRoot === null) {
			return self::fail(self::$rLastError ?: 'NOT_INITIALISED');
		}
		if (self::recordClass($rTag, $rPayload) === false) {
			return false;
		}
		return self::panelSign($rRoot['seed'], $rTag, $rPayload);
	}

	/** `cluster_lease_issue`: exp = min(token_exp + tolerance (0-24 h), now + 26 h), signed under `lea`. */
	public static function leaseIssue(array $rP): array|false {
		$rRoot = self::root();
		if ($rRoot === null) {
			return self::fail(self::$rLastError ?: 'NOT_INITIALISED');
		}
		$rNow = self::now();
		$rTolerance = max(0, min(self::MAX_TOLERANCE_H, (int) ($rP['tolerance_h'] ?? 0)));
		$rExp = min((int) ($rP['token_exp'] ?? $rNow) + $rTolerance * 3600, $rNow + self::MAX_LEASE_SEC);
		$rDoc = (string) json_encode([
			'v' => 1, 'typ' => 'xcvm-lease', 'node_uuid' => (string) ($rP['node_uuid'] ?? ''), 'server_id' => (int) ($rP['server_id'] ?? 0),
			'gen' => (int) ($rP['gen'] ?? 0), 'iat' => $rNow, 'exp' => $rExp, 'kid' => bin2hex(substr($rRoot['b'], 0, 4)),
		], JSON_UNESCAPED_SLASHES);
		return ['payload' => $rDoc, 'sig' => self::panelSign($rRoot['seed'], 'lea', $rDoc), 'exp' => $rExp];
	}

	/** `cluster_open_sealed`: a pre-token SEAL body addressed to the panel box key. */
	public static function openSealed(string $rPurpose, string $rSealed, string $rContext = ''): string|false {
		if (!in_array($rPurpose, self::SEALED_PURPOSES, true)) {
			return self::fail('PURPOSE');
		}
		$rRoot = self::root();
		if ($rRoot === null) {
			return self::fail(self::$rLastError ?: 'NOT_INITIALISED');
		}
		$rPlain = Seal::open($rRoot['box_sk'], $rPurpose, $rContext, $rSealed);
		return $rPlain ?? self::fail('SEAL');
	}

	// ──────────────────────────────────────────────────── disaster recovery

	/**
	 * `cluster_export_keys`: the root and the floors under Argon2id of the
	 * passphrase (XChaCha20-Poly1305). A passphrase under 20 characters is
	 * refused (`ARG:passphrase`).
	 */
	public static function exportKeys(string $rPassphrase): string|false {
		if (strlen($rPassphrase) < 20) {
			return self::fail('ARG:passphrase');
		}
		$rRoot = self::root();
		if ($rRoot === null) {
			return self::fail(self::$rLastError ?: 'NOT_INITIALISED');
		}
		$rJson = (string) json_encode(['seed' => bin2hex($rRoot['seed']), 'prk' => bin2hex($rRoot['prk']), 'b' => bin2hex($rRoot['b']), 'box_sk' => bin2hex($rRoot['box_sk']), 'created' => $rRoot['created'], 'floors' => self::floors(), 'exported_at' => time()]);
		$rSalt = random_bytes(SODIUM_CRYPTO_PWHASH_SALTBYTES);
		$rKey = sodium_crypto_pwhash(32, $rPassphrase, $rSalt, SODIUM_CRYPTO_PWHASH_OPSLIMIT_MODERATE, SODIUM_CRYPTO_PWHASH_MEMLIMIT_MODERATE, SODIUM_CRYPTO_PWHASH_ALG_ARGON2ID13);
		$rNonce = random_bytes(SODIUM_CRYPTO_AEAD_XCHACHA20POLY1305_IETF_NPUBBYTES);
		return self::DR_MAGIC . "\x01" . $rSalt . $rNonce . sodium_crypto_aead_xchacha20poly1305_ietf_encrypt($rJson, self::DR_MAGIC, $rNonce, $rKey);
	}

	/** `cluster_import_keys`: never replaces a different root (`ROOT_EXISTS`); the same one again is a no-op. */
	public static function importKeys(string $rBundle, string $rPassphrase): array|false {
		$rHead = strlen(self::DR_MAGIC) + 1;
		$rSaltLen = SODIUM_CRYPTO_PWHASH_SALTBYTES;
		$rNonceLen = SODIUM_CRYPTO_AEAD_XCHACHA20POLY1305_IETF_NPUBBYTES;
		if (strlen($rBundle) < $rHead + $rSaltLen + $rNonceLen + 16 || substr($rBundle, 0, $rHead) !== self::DR_MAGIC . "\x01") {
			return self::fail('CRYPTO');
		}
		$rKey = sodium_crypto_pwhash(32, $rPassphrase, substr($rBundle, $rHead, $rSaltLen), SODIUM_CRYPTO_PWHASH_OPSLIMIT_MODERATE, SODIUM_CRYPTO_PWHASH_MEMLIMIT_MODERATE, SODIUM_CRYPTO_PWHASH_ALG_ARGON2ID13);
		$rJson = sodium_crypto_aead_xchacha20poly1305_ietf_decrypt(substr($rBundle, $rHead + $rSaltLen + $rNonceLen), self::DR_MAGIC, substr($rBundle, $rHead + $rSaltLen, $rNonceLen), $rKey);
		$rData = $rJson === false ? null : json_decode($rJson, true);
		if (!is_array($rData)) {
			return self::fail('CRYPTO');
		}
		$rIn = ['seed' => (string) hex2bin($rData['seed']), 'prk' => (string) hex2bin($rData['prk']), 'b' => (string) hex2bin($rData['b']), 'box_sk' => (string) hex2bin($rData['box_sk']), 'created' => (int) $rData['created']];
		$rHave = self::root();
		if ($rHave === null && self::$rLastError === 'ROOT_UNREADABLE') {
			return self::fail('ROOT_UNREADABLE');
		}
		if ($rHave !== null && !hash_equals($rHave['seed'], $rIn['seed'])) {
			return self::fail('ROOT_EXISTS');
		}
		$rCreated = $rHave === null;
		if ($rCreated && !self::saveRoot($rIn)) {
			return self::fail('IO');
		}
		foreach ((array) ($rData['floors'] ?? []) as $rUuid => $rF) {
			self::nodeGen((string) $rUuid, (int) ($rF['gen'] ?? 0), (int) ($rF['min_epoch'] ?? 0));
		}
		$rKeys = self::panelKeys($rIn);
		return ['created' => $rCreated, 'panel_sign_pub' => $rKeys['panel_sign_pub'], 'panel_box_pub' => $rKeys['panel_box_pub'], 'panel_fp' => $rKeys['panel_fp'], 'nodes' => count((array) ($rData['floors'] ?? [])), 'exported_at' => (int) ($rData['exported_at'] ?? 0)];
	}

	/** Tests: forget the cached root (after the files changed underneath). */
	public static function reset(): void {
		self::$rRoot = null;
		self::$rLastError = '';
	}
}
