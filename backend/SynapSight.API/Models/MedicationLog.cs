using System;

namespace SynapSight.API.Models
{
    public class MedicationLog
    {
        public int Id { get; set; }
        public int PrescriptionId { get; set; }
        public Prescription? Prescription { get; set; }
        public DateTime TimeTaken { get; set; }
        public bool IsLate { get; set; }
    }
}
