namespace SynapSight.API.Models
{
    public class AddPrescriptionRequest
    {
        public required string MedicationName { get; set; }
        public required string Dosage { get; set; }
        public required string Instructions { get; set; }
    }
}
