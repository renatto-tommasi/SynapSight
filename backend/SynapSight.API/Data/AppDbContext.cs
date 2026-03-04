using Microsoft.EntityFrameworkCore;
using SynapSight.API.Models;

namespace SynapSight.API.Data
{
    public class AppDbContext : DbContext
    {
        public AppDbContext(DbContextOptions<AppDbContext> options) : base(options)
        {
        }

        public DbSet<User> Users { get; set; }
        public DbSet<Role> Roles { get; set; }
        public DbSet<Patient> Patients { get; set; }
        public DbSet<Clinician> Clinicians { get; set; }
        public DbSet<Prescription> Prescriptions { get; set; }
        public DbSet<PatientKey> PatientKeys { get; set; }
        public DbSet<MedicationLog> MedicationLogs { get; set; }
        public DbSet<CognitiveTest> CognitiveTests { get; set; }

        protected override void OnModelCreating(ModelBuilder modelBuilder)
        {
            base.OnModelCreating(modelBuilder);

            // Configuring the M:N relationship between Patient and Clinician without cascade delete
            modelBuilder.Entity<Patient>()
                .HasMany(p => p.AttendingClinicians)
                .WithMany(c => c.AssignedPatients)
                .UsingEntity<Dictionary<string, object>>(
                    "PatientClinician",
                    j => j.HasOne<Clinician>().WithMany().HasForeignKey("AttendingCliniciansId").OnDelete(DeleteBehavior.Restrict),
                    j => j.HasOne<Patient>().WithMany().HasForeignKey("AssignedPatientsId").OnDelete(DeleteBehavior.Restrict)
                );

            // 1:N relationship Prescription -> Patient
            modelBuilder.Entity<Prescription>()
                .HasOne(p => p.Patient)
                .WithMany(p => p.Prescriptions)
                .HasForeignKey(p => p.PatientId)
                .OnDelete(DeleteBehavior.Restrict);

            // 1:N relationship Prescription -> Clinician
            modelBuilder.Entity<Prescription>()
                .HasOne(p => p.PrescribingClinician)
                .WithMany(c => c.IssuedPrescriptions)
                .HasForeignKey(p => p.ClinicianId)
                .OnDelete(DeleteBehavior.Restrict);

            // 1:N relationship CognitiveTest -> Patient
            modelBuilder.Entity<CognitiveTest>()
                .HasOne(t => t.Patient)
                .WithMany(p => p.CognitiveTests)
                .HasForeignKey(t => t.PatientId)
                .OnDelete(DeleteBehavior.Cascade);
        }
    }
}
