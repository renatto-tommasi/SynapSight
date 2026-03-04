namespace SynapSight.API.Models
{
    public class Patient
    {
        public int Id { get; set; }
        
        // Link to User account
        public int UserId { get; set; }
        public required User User { get; set; }

        // The key provided by the patient to link to their clinician
        public string? ClinicianKey { get; set; }

        // Base64 Encrypted strings
        public string? EncryptedDateOfBirth { get; set; }
        public string? EncryptedMedicalHistorySummary { get; set; }

        // M:N relationship with Clinicians (via assigned list)
        public List<Clinician> AttendingClinicians { get; set; } = new();

        public List<Prescription> Prescriptions { get; set; } = new();
        
        public List<CognitiveTest> CognitiveTests { get; set; } = new();
    }
}
