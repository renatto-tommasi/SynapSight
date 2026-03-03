namespace SynapSight.API.Models
{
    public class Clinician
    {
        public int Id { get; set; }

        public int UserId { get; set; }
        public required User User { get; set; }

        public required string Specialty { get; set; }
        public required string LicenseNumber { get; set; }

        public bool IsApprovedByAdmin { get; set; } = false;
        
        // This is the private key given to the patient to link and encrypt data
        public string ClinicianKey { get; set; } = Guid.NewGuid().ToString("N");

        public List<Patient> AssignedPatients { get; set; } = new();

        public List<Prescription> IssuedPrescriptions { get; set; } = new();
    }
}
