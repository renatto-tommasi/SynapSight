using System.Security.Cryptography;
using System.Text;

namespace SynapSight.API.Services
{
    public static class EncryptionHelper
    {
        // Encrypt string using the Clinician Key
        // We hash the clinicianKey using SHA256 to ensure we always have a valid 256-bit AES key.
        public static string Encrypt(string plainText, string clinicianKey)
        {
            if (string.IsNullOrEmpty(plainText)) return plainText;

            using var sha256 = SHA256.Create();
            byte[] keyBytes = sha256.ComputeHash(Encoding.UTF8.GetBytes(clinicianKey));

            using var aes = Aes.Create();
            aes.Key = keyBytes;
            aes.GenerateIV();
            
            using var encryptor = aes.CreateEncryptor(aes.Key, aes.IV);
            using var msRaw = new MemoryStream();
            
            // Prefix the cyphertext with the IV so we can decrypt it later
            msRaw.Write(aes.IV, 0, aes.IV.Length);
            
            using (var cryptoStream = new CryptoStream(msRaw, encryptor, CryptoStreamMode.Write))
            using (var writer = new StreamWriter(cryptoStream))
            {
                writer.Write(plainText);
            }
            
            return Convert.ToBase64String(msRaw.ToArray());
        }

        public static string Decrypt(string cipherTextBase64, string clinicianKey)
        {
            if (string.IsNullOrEmpty(cipherTextBase64)) return cipherTextBase64;

            try 
            {
                using var sha256 = SHA256.Create();
                byte[] keyBytes = sha256.ComputeHash(Encoding.UTF8.GetBytes(clinicianKey));

                byte[] fullCipher = Convert.FromBase64String(cipherTextBase64);
                
                using var aes = Aes.Create();
                aes.Key = keyBytes;
                
                // Extract IV from the first 16 bytes
                byte[] iv = new byte[aes.BlockSize / 8];
                Array.Copy(fullCipher, 0, iv, 0, iv.Length);
                aes.IV = iv;

                using var ms = new MemoryStream(fullCipher, iv.Length, fullCipher.Length - iv.Length);
                using var decryptor = aes.CreateDecryptor(aes.Key, aes.IV);
                using var cryptoStream = new CryptoStream(ms, decryptor, CryptoStreamMode.Read);
                using var reader = new StreamReader(cryptoStream);

                return reader.ReadToEnd();
            }
            catch
            {
                // Decryption failed. Perhaps wrong key
                return "Decryption Failed (Invalid Key)";
            }
        }
    }
}
