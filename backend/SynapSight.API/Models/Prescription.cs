namespace SynapSight.API.Models
{
    public class Prescription
    {
        public int Id { get; set; }

        public required string EncryptedMedicationName { get; set; }
        public required string EncryptedDosage { get; set; }
        public required string EncryptedInstructions { get; set; }
        public DateTime DatePrescribed { get; set; }
        
        public bool IsActive { get; set; } = true;

        // Foreign keys
        public int PatientId { get; set; }
        public required Patient Patient { get; set; }

        public int ClinicianId { get; set; }
        public required Clinician PrescribingClinician { get; set; }

        public ICollection<MedicationLog> Logs { get; set; } = new List<MedicationLog>();
    }
}
