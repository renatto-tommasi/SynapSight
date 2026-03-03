namespace SynapSight.API.Models
{
    public class RegisterRequest
    {
        public required string Email { get; set; }
        public required string FullName { get; set; }
        public required string Password { get; set; }
        
        // "Patient" or "Clinician"
        public required string RoleType { get; set; }

        // Only required if joining as Patient
        public string? ClinicianKey { get; set; }

        // Optional Patient Data
        public string? DateOfBirth { get; set; }
        
        // Clinician Specific Data
        public string? Specialty { get; set; }
        public string? LicenseNumber { get; set; }
    }
}
