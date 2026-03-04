using Azure.Identity;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using SynapSight.API.Data;
using SynapSight.API.Models;
using SynapSight.API.Services;
using System.Text;
using System.Security.Claims;
using Google.Apis.Auth;

var builder = WebApplication.CreateBuilder(args);

// Add services to the container.
builder.Services.AddOpenApi();

// Enable CORS so Flutter can call it locally or deployed
builder.Services.AddCors(options =>
{
    options.AddPolicy("AllowAll", builder => builder.AllowAnyOrigin().AllowAnyMethod().AllowAnyHeader());
});

// Configure JWT Authentication
var jwtSecret = builder.Configuration["JwtSettings:Secret"] ?? "SuperSecretKeyForDevelopmentOnly1234567890!!";
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,
            ValidIssuer = builder.Configuration["JwtSettings:Issuer"] ?? "SynapSightAPI",
            ValidAudience = builder.Configuration["JwtSettings:Audience"] ?? "SynapSightFlutterApp",
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtSecret))
        };
    });

builder.Services.AddAuthorization();
builder.Services.AddSingleton<JwtService>();

// ==========================================================
// 1. AZURE KEY VAULT INTEGRATION
// ==========================================================
// In production or when hosted in Azure Container Apps, this will use the Managed Identity automatically.
// Make sure to replace "synapsight-vault" with your actual Key Vault name.
var keyVaultName = "synapsight-vault";
var keyVaultUri = new Uri($"https://{keyVaultName}.vault.azure.net/");

try
{
    // This tells the configuration system to pull secrets directly from Key Vault
    builder.Configuration.AddAzureKeyVault(keyVaultUri, new DefaultAzureCredential());
}
catch (Exception ex)
{
    Console.WriteLine($"Could not connect to Key Vault (this is normal if running locally without Azure login). Error: {ex.Message}");
}

// ==========================================================
// 2. DATABASE CONNECTION
// ==========================================================
// It looks for a secret named "DatabaseConnectionString" in Key Vault, or local appsettings.json fallback.
var connectionString = builder.Configuration["DatabaseConnectionString"];

if (string.IsNullOrEmpty(connectionString))
{
    // Fallback for local development if KeyVault is unreachable
    connectionString = "Server=(localdb)\\mssqllocaldb;Database=SynapSightDB_Dev;Trusted_Connection=True;Encrypt=False;";
}

builder.Services.AddDbContext<AppDbContext>(options =>
{
    options.UseSqlServer(connectionString);
});

var app = builder.Build();

// Run database migrations and seeding
DatabaseInitializer.Initialize(app.Services);

app.UseCors("AllowAll");

app.UseAuthentication();
app.UseAuthorization();

// ==========================================================
// 4. AUTH & REGISTRATION ENDPOINTS
// ==========================================================

app.MapPost("/api/auth/register", async (RegisterRequest req, AppDbContext db) =>
{
    // Check if user exists
    if (await db.Users.AnyAsync(u => u.Email == req.Email))
        return Results.BadRequest("Email already in use.");

    var role = await db.Roles.FirstOrDefaultAsync(r => r.Name == req.RoleType);
    if (role == null) return Results.BadRequest("Invalid role.");

    var newUser = new User
    {
        Email = req.Email,
        FullName = req.FullName,
        PasswordHash = req.Password, // WARNING: In production, hash this with BCrypt!
        RoleId = role.Id
    };

    db.Users.Add(newUser);
    await db.SaveChangesAsync();

    if (req.RoleType == "Clinician")
    {
        var newClinician = new Clinician
        {
            UserId = newUser.Id,
            User = newUser,
            Specialty = req.Specialty ?? "General",
            LicenseNumber = req.LicenseNumber ?? "Unknown",
            IsApprovedByAdmin = false, // Must be approved by SuperAdmin!
            ClinicianKey = Guid.NewGuid().ToString("N") // Generate their private key
        };
        db.Clinicians.Add(newClinician);
        await db.SaveChangesAsync();
        
        return Results.Ok(new { Message = "Clinician registered successfully. Please wait for Admin approval.", ClinicianId = newClinician.Id });
    }
    else if (req.RoleType == "Patient")
    {
        if (string.IsNullOrEmpty(req.ClinicianKey))
            return Results.BadRequest("Patients must provide a valid Clinician Key to register.");

        var pKey = await db.PatientKeys.Include(k => k.Clinician).FirstOrDefaultAsync(k => k.KeyValue == req.ClinicianKey && !k.IsUsed);
        if (pKey == null || pKey.Clinician == null) return Results.BadRequest("Invalid or already used Key. Doctor not found.");

        var newPatient = new Patient
        {
            UserId = newUser.Id,
            User = newUser,
            ClinicianKey = req.ClinicianKey,
            EncryptedDateOfBirth = EncryptionHelper.Encrypt(req.DateOfBirth ?? "Unknown", req.ClinicianKey),
            EncryptedMedicalHistorySummary = EncryptionHelper.Encrypt("New Patient", req.ClinicianKey)
        };
        
        db.Patients.Add(newPatient);
        
        // Link patient to that specific clinician
        pKey.Clinician.AssignedPatients.Add(newPatient);
        pKey.IsUsed = true;
        
        await db.SaveChangesAsync();

        return Results.Ok(new { Message = "Patient registered and linked to Clinician successfully.", PatientId = newPatient.Id });
    }

    return Results.BadRequest("Error creating user profile.");
});

app.MapPost("/api/auth/login", async (LoginRequest req, AppDbContext db, JwtService jwtService) =>
{
    var user = await db.Users.FirstOrDefaultAsync(u => u.Email == req.Email);
    // Note: In production, compare using BCrypt.Verify
    if (user == null || user.PasswordHash != req.Password)
        return Results.Unauthorized();

    var role = await db.Roles.FindAsync(user.RoleId);
    var roleName = role!.Name;
    string? clinicianKeyForJwt = null;

    if (roleName == "Clinician")
    {
        var clinician = await db.Clinicians.FirstOrDefaultAsync(c => c.UserId == user.Id);
        clinicianKeyForJwt = clinician?.ClinicianKey;
    }
    else if (roleName == "Patient")
    {
        var patient = await db.Patients.FirstOrDefaultAsync(p => p.UserId == user.Id);
        clinicianKeyForJwt = patient?.ClinicianKey;
    }

    var jwt = jwtService.GenerateToken(user, roleName, clinicianKeyForJwt);
    return Results.Ok(new { Token = jwt, Role = roleName, UserId = user.Id });
});

app.MapPost("/api/auth/google", async (GoogleAuthRequest req, AppDbContext db, JwtService jwtService) =>
{
    try
    {
        // 1. Validate the Token with Google's servers
        var payload = await GoogleJsonWebSignature.ValidateAsync(req.IdToken);
        if (payload == null) return Results.Unauthorized();

        // 2. Check if the user already exists in our DB
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == payload.Email);
        var roleName = "Unknown";
        string? clinicianKeyForJwt = null;

        if (user == null)
        {
            // 3. User doesn't exist. This is a NEW REGISTRATION via Google
            if (string.IsNullOrEmpty(req.RoleType))
                return Results.BadRequest(new { message = "RoleType Required", reason = "new_user" });

            var role = await db.Roles.FirstOrDefaultAsync(r => r.Name == req.RoleType);
            if (role == null) return Results.BadRequest("Invalid role.");

            user = new User
            {
                Email = payload.Email,
                FullName = payload.Name,
                PasswordHash = "OAUTH_USER", // Distinguish from organic users
                RoleId = role.Id
            };
            db.Users.Add(user);
            await db.SaveChangesAsync();

            roleName = role.Name;

            if (req.RoleType == "Clinician")
            {
                var newClinician = new Clinician
                {
                    UserId = user.Id,
                    User = user,
                    Specialty = "General",
                    LicenseNumber = "Pending",
                    IsApprovedByAdmin = false,
                    ClinicianKey = Guid.NewGuid().ToString("N")
                };
                db.Clinicians.Add(newClinician);
                await db.SaveChangesAsync();
                clinicianKeyForJwt = newClinician.ClinicianKey;
            }
            else if (req.RoleType == "Patient")
            {
                if (string.IsNullOrEmpty(req.ClinicianKey))
                    return Results.BadRequest("Patients must provide a valid Clinician Key to register.");

                var pKey = await db.PatientKeys.Include(k => k.Clinician).FirstOrDefaultAsync(k => k.KeyValue == req.ClinicianKey && !k.IsUsed);
                if (pKey == null || pKey.Clinician == null) return Results.BadRequest("Invalid or already used Key.");

                var newPatient = new Patient
                {
                    UserId = user.Id,
                    User = user,
                    ClinicianKey = req.ClinicianKey,
                    EncryptedDateOfBirth = EncryptionHelper.Encrypt("Unknown", req.ClinicianKey),
                    EncryptedMedicalHistorySummary = EncryptionHelper.Encrypt("New Google Patient", req.ClinicianKey)
                };
                
                db.Patients.Add(newPatient);
                pKey.Clinician.AssignedPatients.Add(newPatient);
                pKey.IsUsed = true;
                await db.SaveChangesAsync();
                clinicianKeyForJwt = req.ClinicianKey;
            }
        }
        else
        {
            // 4. Existing user logging in
            var role = await db.Roles.FindAsync(user.RoleId);
            roleName = role!.Name;

            if (roleName == "Clinician")
            {
                var clinician = await db.Clinicians.FirstOrDefaultAsync(c => c.UserId == user.Id);
                clinicianKeyForJwt = clinician?.ClinicianKey;
            }
            else if (roleName == "Patient")
            {
                var patient = await db.Patients.FirstOrDefaultAsync(p => p.UserId == user.Id);
                clinicianKeyForJwt = patient?.ClinicianKey;
            }
        }

        // Generate the JWT 
        var jwt = jwtService.GenerateToken(user, roleName, clinicianKeyForJwt);
        
        return Results.Ok(new { Token = jwt, Role = roleName, UserId = user.Id });
    }
    catch (InvalidJwtException)
    {
        return Results.Unauthorized();
    }
});

app.MapGet("/", () => "SynapSight API is running.");

// Patient Endpoint: View their meds
app.MapGet("/api/patient/meds", async (ClaimsPrincipal user, AppDbContext db) =>
{
    var userIdStr = user.FindFirstValue(ClaimTypes.NameIdentifier);
    if (!int.TryParse(userIdStr, out int userId)) return Results.Unauthorized();

    var patient = await db.Patients
        .Include(p => p.Prescriptions)
        .ThenInclude(pr => pr.PrescribingClinician)
        .ThenInclude(c => c.User)
        .FirstOrDefaultAsync(p => p.UserId == userId);

    if (patient == null) return Results.NotFound();

    var key = patient.ClinicianKey ?? "";

    var meds = patient.Prescriptions
        .Where(p => p.IsActive)
        .Select(p => new {
            p.Id, 
            MedicationName = EncryptionHelper.Decrypt(p.EncryptedMedicationName, key), 
            Dosage = EncryptionHelper.Decrypt(p.EncryptedDosage, key), 
            Instructions = EncryptionHelper.Decrypt(p.EncryptedInstructions, key), 
            p.DatePrescribed, 
            ClinicianName = p.PrescribingClinician.User.FullName
        })
        .ToList();
        
    return Results.Ok(meds);
}).RequireAuthorization(policy => policy.RequireRole("Patient"));

// Clinician Endpoint: View their patients
app.MapGet("/api/clinician/patients", async (ClaimsPrincipal user, AppDbContext db) =>
{
    var userIdStr = user.FindFirstValue(ClaimTypes.NameIdentifier);
    if (!int.TryParse(userIdStr, out int userId)) return Results.Unauthorized();

    var clinician = await db.Clinicians.FirstOrDefaultAsync(c => c.UserId == userId);
    if (clinician == null || !clinician.IsApprovedByAdmin) return Results.Unauthorized();

    var patients = await db.Patients
        .Where(p => p.AttendingClinicians.Any(c => c.Id == clinician.Id))
        .Include(p => p.User)
        .Include(p => p.Prescriptions)
        .ToListAsync();

    var result = patients.Select(p => new {
        p.Id, 
        p.User.FullName, 
        DateOfBirth = p.EncryptedDateOfBirth != null ? EncryptionHelper.Decrypt(p.EncryptedDateOfBirth, p.ClinicianKey ?? "") : "Unknown", 
        ActivePrescriptionsCount = p.Prescriptions.Count(pr => pr.IsActive)
    }).ToList();
    
    return Results.Ok(result);
}).RequireAuthorization(policy => policy.RequireRole("Clinician"));

// Admin Endpoint: System Metrics
app.MapGet("/api/admin/metrics", async (AppDbContext db) =>
{
    var metrics = new {
        TotalClinicians = await db.Clinicians.CountAsync(),
        PendingClinicians = await db.Clinicians.CountAsync(c => !c.IsApprovedByAdmin),
        TotalPatients = await db.Patients.CountAsync(),
        ActivePrescriptions = await db.Prescriptions.CountAsync(p => p.IsActive)
    };
    return Results.Ok(metrics);
}).RequireAuthorization(policy => policy.RequireRole("SuperAdmin"));

// Admin Endpoint: Approve Clinician
app.MapPost("/api/admin/approve-clinician/{clinicianId}", async (int clinicianId, AppDbContext db) =>
{
    var clinician = await db.Clinicians.FindAsync(clinicianId);
    if (clinician == null) return Results.NotFound("Clinician not found.");
    
    clinician.IsApprovedByAdmin = true;
    await db.SaveChangesAsync();
    
    return Results.Ok(new { message = "Clinician approved.", clinicianKey = clinician.ClinicianKey });
}).RequireAuthorization(policy => policy.RequireRole("SuperAdmin"));

// Admin Endpoint: Get All Clinicians
app.MapGet("/api/admin/all-clinicians", async (AppDbContext db) =>
{
    var all = await db.Clinicians
        .Include(c => c.User)
        .Select(c => new {
            c.Id,
            c.User.FullName,
            c.User.Email,
            c.Specialty,
            c.LicenseNumber,
            c.IsApprovedByAdmin
        })
        .ToListAsync();
        
    return Results.Ok(all);
}).RequireAuthorization(policy => policy.RequireRole("SuperAdmin"));

// Clinician Endpoint: Generate Patient Key
app.MapPost("/api/clinician/generate-patient-key", async (ClaimsPrincipal user, AppDbContext db) =>
{
    var userIdStr = user.FindFirstValue(ClaimTypes.NameIdentifier);
    if (!int.TryParse(userIdStr, out int userId)) return Results.Unauthorized();

    var clinician = await db.Clinicians.FirstOrDefaultAsync(c => c.UserId == userId);
    if (clinician == null || !clinician.IsApprovedByAdmin) return Results.Unauthorized();

    var newKey = Guid.NewGuid().ToString("N");
    var patientKey = new PatientKey
    {
        KeyValue = newKey,
        ClinicianId = clinician.Id,
        IsUsed = false
    };

    db.PatientKeys.Add(patientKey);
    await db.SaveChangesAsync();

    return Results.Ok(new { PatientKey = newKey });
}).RequireAuthorization(policy => policy.RequireRole("Clinician"));

// Clinician Endpoint: View Pending Keys
app.MapGet("/api/clinician/pending-keys", async (ClaimsPrincipal user, AppDbContext db) =>
{
    var userIdStr = user.FindFirstValue(ClaimTypes.NameIdentifier);
    if (!int.TryParse(userIdStr, out int userId)) return Results.Unauthorized();

    var clinician = await db.Clinicians.FirstOrDefaultAsync(c => c.UserId == userId);
    if (clinician == null || !clinician.IsApprovedByAdmin) return Results.Unauthorized();

    var pendingKeys = await db.PatientKeys
        .Where(k => k.ClinicianId == clinician.Id && !k.IsUsed)
        .Select(k => new { k.KeyValue })
        .ToListAsync();

    return Results.Ok(pendingKeys);
}).RequireAuthorization(policy => policy.RequireRole("Clinician"));

// Clinician Endpoint: View Patient Details
app.MapGet("/api/clinician/patient/{patientId}", async (int patientId, ClaimsPrincipal user, AppDbContext db) =>
{
    var userIdStr = user.FindFirstValue(ClaimTypes.NameIdentifier);
    if (!int.TryParse(userIdStr, out int userId)) return Results.Unauthorized();

    var clinician = await db.Clinicians.FirstOrDefaultAsync(c => c.UserId == userId);
    if (clinician == null || !clinician.IsApprovedByAdmin) return Results.Unauthorized();

    var patient = await db.Patients
        .Include(p => p.User)
        .Include(p => p.Prescriptions)
            .ThenInclude(pr => pr.Logs)
        .Include(p => p.CognitiveTests)
        .FirstOrDefaultAsync(p => p.Id == patientId && p.AttendingClinicians.Any(c => c.Id == clinician.Id));

    if (patient == null) return Results.NotFound("Patient not found or not assigned to you.");

    var key = patient.ClinicianKey ?? "";

    var details = new
    {
        patient.Id,
        patient.User.FullName,
        patient.User.Email,
        DateOfBirth = patient.EncryptedDateOfBirth != null ? EncryptionHelper.Decrypt(patient.EncryptedDateOfBirth, key) : "Unknown",
        MedicalHistorySummary = patient.EncryptedMedicalHistorySummary != null ? EncryptionHelper.Decrypt(patient.EncryptedMedicalHistorySummary, key) : "None",
        Prescriptions = patient.Prescriptions.Select(pr => new
        {
            pr.Id,
            MedicationName = EncryptionHelper.Decrypt(pr.EncryptedMedicationName, key),
            Dosage = EncryptionHelper.Decrypt(pr.EncryptedDosage, key),
            Instructions = EncryptionHelper.Decrypt(pr.EncryptedInstructions, key),
            pr.DatePrescribed,
            pr.IsActive,
            Logs = pr.Logs.Select(l => new { l.TimeTaken, l.IsLate }).OrderByDescending(l => l.TimeTaken).ToList()
        }).ToList(),
        CognitiveTests = patient.CognitiveTests.OrderByDescending(t => t.Timestamp).ToList()
    };

    return Results.Ok(details);
}).RequireAuthorization(policy => policy.RequireRole("Clinician"));

// Clinician Endpoint: Delete Pending Key
app.MapDelete("/api/clinician/pending-key/{key}", async (string key, ClaimsPrincipal user, AppDbContext db) =>
{
    var userIdStr = user.FindFirstValue(ClaimTypes.NameIdentifier);
    if (!int.TryParse(userIdStr, out int userId)) return Results.Unauthorized();

    var clinician = await db.Clinicians.FirstOrDefaultAsync(c => c.UserId == userId);
    if (clinician == null || !clinician.IsApprovedByAdmin) return Results.Unauthorized();

    var patientKey = await db.PatientKeys.FirstOrDefaultAsync(k => k.KeyValue == key && k.ClinicianId == clinician.Id && !k.IsUsed);
    if (patientKey == null) return Results.NotFound("Pending key not found or already used/deleted.");

    db.PatientKeys.Remove(patientKey);
    await db.SaveChangesAsync();

    return Results.Ok(new { Message = "Pending key deleted successfully." });
}).RequireAuthorization(policy => policy.RequireRole("Clinician"));

// Clinician Endpoint: Delete Patient (Hard Cascade)
app.MapDelete("/api/clinician/patient/{patientId}", async (int patientId, ClaimsPrincipal user, AppDbContext db) =>
{
    var userIdStr = user.FindFirstValue(ClaimTypes.NameIdentifier);
    if (!int.TryParse(userIdStr, out int userId)) return Results.Unauthorized();

    var clinician = await db.Clinicians.FirstOrDefaultAsync(c => c.UserId == userId);
    if (clinician == null || !clinician.IsApprovedByAdmin) return Results.Unauthorized();

    // Bring in Patient and cascading records
    var patient = await db.Patients
        .Include(p => p.AttendingClinicians)
        .Include(p => p.Prescriptions)
            .ThenInclude(pr => pr.Logs)
        .Include(p => p.User)
        .FirstOrDefaultAsync(p => p.Id == patientId && p.AttendingClinicians.Any(c => c.Id == clinician.Id));

    if (patient == null) return Results.NotFound("Patient not found or not assigned to you.");

    using var transaction = await db.Database.BeginTransactionAsync();
    try
    {
        // 1. Delete all Medication Logs for all their Prescriptions
        var allMedLogs = patient.Prescriptions.SelectMany(pr => pr.Logs).ToList();
        db.MedicationLogs.RemoveRange(allMedLogs);

        // 2. Delete all Prescriptions
        db.Prescriptions.RemoveRange(patient.Prescriptions);

        // 3. Unlink from Clinician (M:N junction table)
        patient.AttendingClinicians.Clear();

        // 4. Delete the overarching User account
        var baseUserAccount = patient.User;
        
        // 5. Delete Patient entity
        db.Patients.Remove(patient);
        
        // 6. Delete User entity
        db.Users.Remove(baseUserAccount);

        await db.SaveChangesAsync();
        await transaction.CommitAsync();

        return Results.Ok(new { Message = "Patient completely deleted." });
    }
    catch (Exception ex)
    {
        await transaction.RollbackAsync();
        return Results.Problem($"Failed to delete patient: {ex.Message}");
    }
}).RequireAuthorization(policy => policy.RequireRole("Clinician"));

// Patient Endpoint: Log Medication
app.MapPost("/api/patient/log-medication/{prescriptionId}", async (int prescriptionId, ClaimsPrincipal user, AppDbContext db) =>
{
    var userIdStr = user.FindFirstValue(ClaimTypes.NameIdentifier);
    if (!int.TryParse(userIdStr, out int userId)) return Results.Unauthorized();

    var patient = await db.Patients.FirstOrDefaultAsync(p => p.UserId == userId);
    if (patient == null) return Results.Unauthorized();

    var prescription = await db.Prescriptions.FirstOrDefaultAsync(p => p.Id == prescriptionId && p.PatientId == patient.Id);
    if (prescription == null) return Results.NotFound("Prescription not found.");

    var now = DateTime.UtcNow;
    // Mark late if the patient took it more than 2 hours after the originally prescribed timestamp (or schedule if added later)
    var isLate = now > prescription.DatePrescribed.AddHours(2);

    var log = new MedicationLog
    {
        PrescriptionId = prescription.Id,
        TimeTaken = now,
        IsLate = isLate
    };

    db.MedicationLogs.Add(log);
    await db.SaveChangesAsync();

    return Results.Ok(new { Message = "Medication logged.", IsLate = isLate });
}).RequireAuthorization(policy => policy.RequireRole("Patient"));

// Clinician Endpoint: Add Prescription
app.MapPost("/api/clinician/patient/{patientId}/prescription", async (int patientId, AddPrescriptionRequest req, ClaimsPrincipal user, AppDbContext db) =>
{
    var userIdStr = user.FindFirstValue(ClaimTypes.NameIdentifier);
    if (!int.TryParse(userIdStr, out int userId)) return Results.Unauthorized();

    var clinician = await db.Clinicians.FirstOrDefaultAsync(c => c.UserId == userId);
    if (clinician == null || !clinician.IsApprovedByAdmin) return Results.Unauthorized();

    var patient = await db.Patients.FirstOrDefaultAsync(p => p.Id == patientId && p.AttendingClinicians.Any(c => c.Id == clinician.Id));
    if (patient == null) return Results.NotFound("Patient not found or not assigned to you.");

    var key = patient.ClinicianKey ?? "";

    var prescription = new Prescription
    {
        EncryptedMedicationName = EncryptionHelper.Encrypt(req.MedicationName, key),
        EncryptedDosage = EncryptionHelper.Encrypt(req.Dosage, key),
        EncryptedInstructions = EncryptionHelper.Encrypt(req.Instructions, key),
        DatePrescribed = DateTime.UtcNow,
        PatientId = patient.Id,
        Patient = patient,
        ClinicianId = clinician.Id,
        PrescribingClinician = clinician,
        IsActive = true
    };

    db.Prescriptions.Add(prescription);
    await db.SaveChangesAsync();

    return Results.Ok(new { Message = "Prescription added successfully." });
}).RequireAuthorization(policy => policy.RequireRole("Clinician"));

// Clinician Endpoint: Submit Cognitive Test Results
app.MapPost("/api/clinician/patient/{patientId}/cognitive-test", async (int patientId, HttpContext ctx, ClaimsPrincipal user, AppDbContext db) =>
{
    var userIdStr = user.FindFirstValue(ClaimTypes.NameIdentifier);
    if (!int.TryParse(userIdStr, out int userId)) return Results.Unauthorized();

    // Verify clinician
    var clinician = await db.Clinicians.FirstOrDefaultAsync(c => c.UserId == userId);
    if (clinician == null || !clinician.IsApprovedByAdmin) return Results.Unauthorized();

    // Verify patient belongs to clinician
    var patient = await db.Patients.FirstOrDefaultAsync(p => p.Id == patientId && p.AttendingClinicians.Any(c => c.Id == clinician.Id));
    if (patient == null) return Results.NotFound("Patient not found or not assigned to you.");

    // Read the body
    var testResult = await ctx.Request.ReadFromJsonAsync<CognitiveTest>();
    if (testResult == null) return Results.BadRequest("Invalid payload.");

    testResult.PatientId = patient.Id;
    testResult.Timestamp = DateTime.UtcNow;

    db.CognitiveTests.Add(testResult);
    await db.SaveChangesAsync();

    return Results.Ok(new { Message = "Cognitive test results saved successfully." });
}).RequireAuthorization(policy => policy.RequireRole("Clinician"));

app.Run();
