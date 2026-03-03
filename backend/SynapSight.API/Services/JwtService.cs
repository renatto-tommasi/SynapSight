using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Text;
using Microsoft.IdentityModel.Tokens;
using SynapSight.API.Models;

namespace SynapSight.API.Services
{
    public class JwtService
    {
        private readonly IConfiguration _config;
        public JwtService(IConfiguration config)
        {
            _config = config;
        }

        public string GenerateToken(User user, string roleName, string? clinicianKey = null)
        {
            // In a real app, this key would be in Azure Key Vault. 
            // For dev, we will use a fallback or a config value.
            var secretKey = _config["JwtSettings:Secret"] ?? "SuperSecretKeyForDevelopmentOnly1234567890!!";
            var issuer = _config["JwtSettings:Issuer"] ?? "SynapSightAPI";
            var audience = _config["JwtSettings:Audience"] ?? "SynapSightFlutterApp";

            var securityKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(secretKey));
            var credentials = new SigningCredentials(securityKey, SecurityAlgorithms.HmacSha256);

            var claims = new List<Claim>
            {
                new Claim(JwtRegisteredClaimNames.Sub, user.Id.ToString()),
                new Claim(JwtRegisteredClaimNames.Email, user.Email),
                new Claim("FullName", user.FullName),
                new Claim(ClaimTypes.Role, roleName)
            };

            // If the user is a Patient OR Clinician, we embed the relevant key in the token 
            // so we don't have to look it up from the DB every single time they make an API call
            if (!string.IsNullOrEmpty(clinicianKey))
            {
                claims.Add(new Claim("ClinicianKey", clinicianKey));
            }

            var tokenDescriptor = new SecurityTokenDescriptor
            {
                Subject = new ClaimsIdentity(claims),
                Expires = DateTime.UtcNow.AddHours(24),
                Issuer = issuer,
                Audience = audience,
                SigningCredentials = credentials
            };

            var tokenHandler = new JwtSecurityTokenHandler();
            var token = tokenHandler.CreateToken(tokenDescriptor);
            
            return tokenHandler.WriteToken(token);
        }
    }
}
