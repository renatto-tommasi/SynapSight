namespace SynapSight.API.Models
{
    public class GoogleAuthRequest
    {
        public required string IdToken { get; set; }
        
        // "Patient" or "Clinician" (Used when they are logging in for the FIRST time and need an account created)
        public string? RoleType { get; set; }
        
        // For new Patients
        public string? ClinicianKey { get; set; }
    }
}
