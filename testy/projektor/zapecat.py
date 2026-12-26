# To, čo robí iPhone (CryptoKit): zašifruje súbor pre verejný kľúč televízora. Použitie: zapecat.py <kľúč base64url> <súbor>
import base64, os, sys
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat
raw = base64.urlsafe_b64decode(sys.argv[1] + "=" * (-len(sys.argv[1]) % 4))
theirs = ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), raw); mine = ec.generate_private_key(ec.SECP256R1())
key = HKDF(hashes.SHA256(), 32, b"", b"kino-prenos-1").derive(mine.exchange(ec.ECDH(), theirs)); nonce = os.urandom(12)
out = mine.public_key().public_bytes(Encoding.X962, PublicFormat.UncompressedPoint) + nonce + AESGCM(key).encrypt(nonce, open(sys.argv[2], "rb").read(), None)
print(base64.urlsafe_b64encode(out).decode().rstrip("="), end="")
