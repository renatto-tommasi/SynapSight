namespace SynapSight.API.Models
{
    public class User
    {
        public int Id { get; set; }
        public required string Email { get; set; }
        public required string FullName { get; set; }
        public required string PasswordHash { get; set; } // Hashed password
        
        public int RoleId { get; set; }
        public Role? Role { get; set; }

        public Patient? PatientProfile { get; set; }
        public Clinician? ClinicianProfile { get; set; }
    }
}
