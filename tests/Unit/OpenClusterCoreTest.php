<?php

namespace XcVm\Tests\Unit;

use PHPUnit\Framework\TestCase;
use XcVm\Core\Compat\OpenClusterCore as C;
use XcVm\Core\Cluster\Crypto\{Seal, PanelSig, Box, Enc, SessionKeys};

/**
 * XC_DM's open cluster core (Core/Compat/OpenClusterCore) against the shared
 * vectors xcvm_core generates from its Rust (byte for byte), and its whole
 * lifecycle on real files: root, token, the agent opening it, both sides'
 * session keys, revocation, signatures, leases, sealing, disaster recovery.
 */
final class OpenClusterCoreTest extends TestCase {
	private string $rDir;

	protected function setUp(): void {
		$this->rDir = sys_get_temp_dir() . '/occ-' . bin2hex(random_bytes(4));
		putenv('XCVM_CONFIG_DIR=' . $this->rDir . '/a');
		C::reset();
	}

	protected function tearDown(): void {
		exec('rm -rf ' . escapeshellarg($this->rDir));
		putenv('XCVM_CONFIG_DIR');
		C::reset();
	}

	public function testVectorsByteForByte(): void {
		$chk = function ($n, $c) { $this->assertTrue((bool) $c, $n); };
		$V = json_decode(file_get_contents(dirname(__DIR__) . '/Support/cluster_vectors.json'), true);
		// binding vector: B and CK (B comes from the licence in Vateron's core; the CK derivation is ours to match)
		$b = $V['binding'];
		$chk('cluster key CK_B', bin2hex(C::clusterKey(hex2bin($b['prk']), hex2bin($b['b']))) === $b['ck']);
		// sign vectors
		$s = $V['sign']; $seed = hex2bin($s['seed']);
		$chk('panel public key', bin2hex(sodium_crypto_sign_publickey(sodium_crypto_sign_seed_keypair($seed))) === $s['public']);
		foreach ($s['cases'] as $i => $c) {
			$chk("signature case $i ({$c['tag']})", bin2hex(C::panelSign($seed, $c['tag'], $c['payload'])) === $c['sig']);
		}
		// token chain, every byte
		$t = $V['token'];
		$root = ['seed' => $seed, 'prk' => hex2bin($t['prk']), 'b' => hex2bin($t['b']), 'box_sk' => str_repeat("\0", 32), 'created' => 0];
		$chk('token vector uses the sign seed', bin2hex(sodium_crypto_sign_publickey(sodium_crypto_sign_seed_keypair($seed))) === $t['panel_sign_pub']);
		$p = ['node_uuid' => $t['node_uuid'], 'server_id' => $t['server_id'], 'gen' => $t['gen'], 'epoch' => $t['epoch'], 'node_sign_pub' => hex2bin($t['node_sign_pub']), 'agent_eph_pub' => hex2bin($t['agent_eph_pub']), 'rotation_min' => $t['rotation_min']];
		$r = C::tokenChain($root, $p, $t['now'], hex2bin($t['ext_eph_sk']), hex2bin($t['seal_eph_sk']), hex2bin($t['seal_nonce']));
		$chk('nbf', $r['nbf'] === $t['nbf']); $chk('exp', $r['exp'] === $t['exp']);
		$z = sodium_crypto_scalarmult(hex2bin($t['ext_eph_sk']), hex2bin($t['agent_eph_pub']));
		$chk('z (key exchange)', bin2hex($z) === $t['z']);
		$chk('token message', bin2hex(C::tokenMsg($t['node_uuid'], $t['server_id'], $t['gen'], hex2bin($t['node_sign_pub']), $t['epoch'], $t['nbf'], $t['exp'], $z)) === $t['token_msg']);
		$chk('token MAC t', bin2hex($r['t']) === $t['t']);
		$chk('token document JSON', $r['doc'] === $t['doc']);
		$chk('document signature', bin2hex(substr($r['body'], 4 + strlen($r['doc']))) === $t['doc_sig']);
		$chk('sealed token (every byte)', bin2hex($r['sealed']) === $t['token_sealed']);
		$k = C::sessionKeys($r['t']);
		foreach (['mac_up', 'mac_down', 'enc_up', 'enc_down'] as $n) { $chk("session key $n", bin2hex($k[$n]) === $t['k_' . $n]); }
		
	}

	public function testLifecycle(): void {
		@mkdir($this->rDir . '/a', 0700, true);
		$chk = function ($n, $c) { $this->assertTrue((bool) $c, $n); };
		$i = C::info(); $chk('info before init: not initialised', $i['initialised'] === false && $i['root_error'] === 'NOT_INITIALISED' && $i['api'] === 1);
		$a = C::init(); $chk('init creates the root', $a['created'] === true); C::reset();
		$b = C::init(); $chk('init again: same root, created=false', $b['created'] === false && $b['panel_sign_pub'] === $a['panel_sign_pub']);
		$i = C::info(); $chk('info after init: open, licensed for tokens, kid set', $i['initialised'] && $i['licensed'] && strlen($i['kid']) === 8);
		$perm = substr(sprintf('%o', fileperms($this->rDir . '/a/cluster/core/root.enc')), -4); $chk("root file mode 0600 ($perm)", $perm === '0600');
		// a node enrols: its own Ed25519 key, a per-epoch X25519 key
		$nodeSign = sodium_crypto_sign_keypair(); $agentSk = random_bytes(32); $uuid = '0f8fad5b-d9cb-469f-a165-70867728950e';
		$p = ['node_uuid' => $uuid, 'server_id' => 5, 'gen' => 1, 'epoch' => 1, 'node_sign_pub' => sodium_crypto_sign_publickey($nodeSign), 'agent_eph_pub' => sodium_crypto_scalarmult_base($agentSk), 'rotation_min' => 60];
		$tok = C::tokenIssue($p); $chk('token issued', is_array($tok) && $tok['exp'] > time());
		// the agent's side: open the sealed token with its per-epoch key, check MAIN's signature, derive keys
		$body = Seal::open($agentSk, 'token', $uuid, $tok['token_sealed']); $chk('agent opens its token', $body !== null);
		$len = unpack('N', substr($body, 0, 4))[1]; $doc = substr($body, 4, $len);
		$chk('token signed by MAIN', PanelSig::verify($i['panel_sign_pub'], 'tok', $doc, substr($body, 4 + $len)));
		$agentKeys = C::sessionKeys(hex2bin(json_decode($doc, true)['token']));
		// MAIN's side: session keys from the stored epoch record
		$s = C::session($tok['epoch_record'], $uuid); $chk('MAIN session from epoch record', is_array($s));
		$chk('both sides hold the same 4 session keys', $s['k_mac_up'] === $agentKeys['mac_up'] && $s['k_mac_down'] === $agentKeys['mac_down'] && $s['k_enc_up'] === $agentKeys['enc_up'] && $s['k_enc_down'] === $agentKeys['enc_down']);
		$sk = \XcVm\Core\Cluster\Crypto\SessionKeys::fromArray($s); $chk('SessionKeys object builds', $sk->rServerID === 5);
		$up = Box::box($agentKeys['enc_up'], 'hb', 'heartbeat'); $chk('agent → MAIN encrypted message opens on MAIN', Box::open($s['k_enc_up'], 'hb', $up) === 'heartbeat');
		$chk('record bound to its node (other uuid refused)', C::session($tok['epoch_record'], 'other-node') === false && C::lastError() === 'RECORD');
		$chk('tampered record refused', C::session('xl1' . str_repeat('A', 60), $uuid) === false);
		// revocation
		C::nodeGen($uuid, 2); $chk('revoked: old token refused', C::session($tok['epoch_record'], $uuid) === false && C::lastError() === 'REVOKED');
		$chk('revoked: new token for old gen refused', C::tokenIssue($p) === false && C::lastError() === 'REVOKED');
		$p['gen'] = 2; $tok2 = C::tokenIssue($p); $chk('new generation gets a token', is_array($tok2) && is_array(C::session($tok2['epoch_record'], $uuid)));
		// signatures and classes
		$cmdR = '{"type":"conn.drop","exp":' . (time() + 60) . ',"args":{"uuid":"abc"}}';
		$chk('conn.drop is restrictive (R)', C::recordClass('cmd', $cmdR) === 'R');
		$sig = C::sign('cmd', $cmdR); $chk('signed command verifies with the panel key', is_string($sig) && PanelSig::verify($i['panel_sign_pub'], 'cmd', $cmdR, $sig));
		$chk('unknown command type refused', C::sign('cmd', '{"type":"nope","exp":' . (time() + 60) . '}') === false && C::lastError() === 'RECORD:type');
		$chk('command without exp refused', C::sign('cmd', '{"type":"conn.drop"}') === false && C::lastError() === 'RECORD:exp');
		$chk('unknown tag refused', C::sign('zzz', '{}') === false);
		// vector classes
		$V = json_decode(file_get_contents(dirname(__DIR__) . '/Support/cluster_vectors.json'), true);
		foreach ($V['sign']['cases'] as $c) { if (isset($c['class']) && $c['tag'] !== 'cmd') { $chk("class of {$c['tag']}", C::recordClass($c['tag'], $c['payload']) === $c['class']); } }
		// lease
		$l = C::leaseIssue(['node_uuid' => $uuid, 'server_id' => 5, 'gen' => 2, 'token_exp' => $tok2['exp'], 'tolerance_h' => 99]);
		$chk('lease capped at 26 h and signed', $l['exp'] <= time() + 26 * 3600 && PanelSig::verify($i['panel_sign_pub'], 'lea', $l['payload'], $l['sig']));
		// sealing to the machine
		$blob = C::sealLocal('demo', 'secret', 'ctx'); $chk('seal local round trip', C::openLocal('demo', $blob, 'ctx') === 'secret');
		$chk('seal local bound to purpose', C::openLocal('other', $blob, 'ctx') === false);
		// pre-token SEAL to the panel box key (enrolment)
		$enrol = Seal::seal($i['panel_box_pub'], 'enrol', 'ctx', 'hello'); $chk('enrol body opens with the panel box key', C::openSealed('enrol', $enrol, 'ctx') === 'hello');
		$chk('other purposes refused', C::openSealed('token', $enrol, 'ctx') === false && C::lastError() === 'PURPOSE');
		// disaster recovery
		$chk('weak passphrase refused', C::exportKeys('short') === false && C::lastError() === 'ARG:passphrase');
		$dr = C::exportKeys('a long recovery passphrase 2026'); $chk('export', is_string($dr));
		$chk('wrong passphrase refused', C::importKeys($dr, 'a long recovery passphrase 2027') === false && C::lastError() === 'CRYPTO');
		$same = C::importKeys($dr, 'a long recovery passphrase 2026'); $chk('import same root: no-op', is_array($same) && $same['created'] === false);
		// a replacement MAIN: empty dir, import
		putenv('XCVM_CONFIG_DIR=' . $this->rDir . '/b'); C::reset();
		$new = C::importKeys($dr, 'a long recovery passphrase 2026'); $chk('replacement MAIN takes the root', is_array($new) && $new['created'] === true && $new['panel_sign_pub'] === $i['panel_sign_pub']);
		$chk('replacement MAIN keeps the floors', C::tokenIssue(['gen' => 1] + $p) === false && C::lastError() === 'REVOKED');
		putenv('XCVM_CONFIG_DIR=' . $this->rDir . '/c'); C::reset(); C::init(); $other = C::importKeys($dr, 'a long recovery passphrase 2026');
		$chk('a different root is never replaced', $other === false && C::lastError() === 'ROOT_EXISTS');
		
	}
}
