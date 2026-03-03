namespace SynapSight.API.Models
{
    public class Role
    {
        public int Id { get; set; }
        public required string Name { get; set; } // e.g. "Patient", "Clinician", "SuperAdmin"
    }
}
