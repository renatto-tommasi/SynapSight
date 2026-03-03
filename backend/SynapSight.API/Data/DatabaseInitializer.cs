using Microsoft.EntityFrameworkCore;
using SynapSight.API.Models;
using SynapSight.API.Services;

namespace SynapSight.API.Data
{
    public static class DatabaseInitializer
    {
        public static void Initialize(IServiceProvider serviceProvider)
        {
            using var scope = serviceProvider.CreateScope();
            var context = scope.ServiceProvider.GetRequiredService<AppDbContext>();

            // 1. Auto Migrate (Creates DB if it doesn't exist and applies pending migrations)
            context.Database.Migrate();

            // 2. Seed Data if empty
            if (!context.Roles.Any())
            {
                var patientRole = new Role { Name = "Patient" };
                var clinicianRole = new Role { Name = "Clinician" };
                var adminRole = new Role { Name = "SuperAdmin" };

                context.Roles.AddRange(patientRole, clinicianRole, adminRole);
                context.SaveChanges();

                var adminUser = new User { Email = "synapsight@admin.com", FullName = "System Admin", PasswordHash = "AdminSuper123!", RoleId = adminRole.Id };
                var clinicianUser = new User { Email = "dr.smith@synapsight.com", FullName = "Dr. Smith", PasswordHash = "hashed_123", RoleId = clinicianRole.Id };
                var patientUser = new User { Email = "john.patient@test.com", FullName = "John Doe", PasswordHash = "hashed_123", RoleId = patientRole.Id };
                
                context.Users.AddRange(adminUser, clinicianUser, patientUser);
                context.SaveChanges();

                var clinicianKey = Guid.NewGuid().ToString("N");
                var clinician = new Clinician { 
                    UserId = clinicianUser.Id, 
                    User = clinicianUser, 
                    Specialty = "Neurology", 
                    LicenseNumber = "MD-12345",
                    IsApprovedByAdmin = true,
                    ClinicianKey = clinicianKey
                };
                
                var patient = new Patient { 
                    UserId = patientUser.Id, 
                    User = patientUser, 
                    ClinicianKey = clinicianKey,
                    EncryptedDateOfBirth = EncryptionHelper.Encrypt("1980-05-15", clinicianKey), 
                    EncryptedMedicalHistorySummary = EncryptionHelper.Encrypt("None", clinicianKey) 
                };

                context.Clinicians.Add(clinician);
                context.Patients.Add(patient);
                context.SaveChanges();

                // Assign Patient to Clinician
                clinician.AssignedPatients.Add(patient);

                // Add the linking key so registration logic holds true for seeded data
                var patientKeyModel = new PatientKey
                {
                    KeyValue = clinicianKey,
                    ClinicianId = clinician.Id,
                    Clinician = clinician,
                    IsUsed = true
                };
                context.PatientKeys.Add(patientKeyModel);

                // Add Prescription
                var prescription = new Prescription
                {
                    EncryptedMedicationName = EncryptionHelper.Encrypt("Amoxicillin 500mg", clinicianKey),
                    EncryptedDosage = EncryptionHelper.Encrypt("1 pill", clinicianKey),
                    EncryptedInstructions = EncryptionHelper.Encrypt("Every 8 hours", clinicianKey),
                    DatePrescribed = DateTime.UtcNow,
                    PatientId = patient.Id,
                    Patient = patient,
                    ClinicianId = clinician.Id,
                    PrescribingClinician = clinician
                };

                context.Prescriptions.Add(prescription);
                context.SaveChanges();
            }
        }
    }
}
