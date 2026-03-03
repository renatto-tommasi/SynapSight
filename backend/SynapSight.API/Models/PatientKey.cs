namespace SynapSight.API.Models
{
    public class PatientKey
    {
        public int Id { get; set; }
        public required string KeyValue { get; set; }
        public int ClinicianId { get; set; }
        public Clinician? Clinician { get; set; }
        public bool IsUsed { get; set; } = false;
    }
}
