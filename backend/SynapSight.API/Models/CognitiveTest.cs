using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace SynapSight.API.Models
{
    public class CognitiveTest
    {
        [Key]
        public int Id { get; set; }

        public int PatientId { get; set; }
        [ForeignKey("PatientId")]
        public Patient? Patient { get; set; }

        public DateTime Timestamp { get; set; }

        public int Accuracy { get; set; }
        public int AvgResponseMs { get; set; }
        public int CorrectCount { get; set; }
        public int TotalAttempted { get; set; }

        // Clinical Biomarkers
        public double AvgEar { get; set; }
        public double CompositeTremor { get; set; }
        public double PitchTremor { get; set; }
        public double YawTremor { get; set; }
    }
}
