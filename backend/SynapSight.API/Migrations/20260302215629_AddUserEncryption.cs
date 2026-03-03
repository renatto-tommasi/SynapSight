using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace SynapSight.API.Migrations
{
    /// <inheritdoc />
    public partial class AddUserEncryption : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.RenameColumn(
                name: "MedicationName",
                table: "Prescriptions",
                newName: "EncryptedMedicationName");

            migrationBuilder.RenameColumn(
                name: "Instructions",
                table: "Prescriptions",
                newName: "EncryptedInstructions");

            migrationBuilder.RenameColumn(
                name: "Dosage",
                table: "Prescriptions",
                newName: "EncryptedDosage");

            migrationBuilder.RenameColumn(
                name: "MedicalHistorySummary",
                table: "Patients",
                newName: "EncryptedMedicalHistorySummary");

            migrationBuilder.RenameColumn(
                name: "DateOfBirth",
                table: "Patients",
                newName: "EncryptedDateOfBirth");

            migrationBuilder.AddColumn<string>(
                name: "ClinicianKey",
                table: "Patients",
                type: "nvarchar(max)",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "ClinicianKey",
                table: "Clinicians",
                type: "nvarchar(max)",
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<bool>(
                name: "IsApprovedByAdmin",
                table: "Clinicians",
                type: "bit",
                nullable: false,
                defaultValue: false);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "ClinicianKey",
                table: "Patients");

            migrationBuilder.DropColumn(
                name: "ClinicianKey",
                table: "Clinicians");

            migrationBuilder.DropColumn(
                name: "IsApprovedByAdmin",
                table: "Clinicians");

            migrationBuilder.RenameColumn(
                name: "EncryptedMedicationName",
                table: "Prescriptions",
                newName: "MedicationName");

            migrationBuilder.RenameColumn(
                name: "EncryptedInstructions",
                table: "Prescriptions",
                newName: "Instructions");

            migrationBuilder.RenameColumn(
                name: "EncryptedDosage",
                table: "Prescriptions",
                newName: "Dosage");

            migrationBuilder.RenameColumn(
                name: "EncryptedMedicalHistorySummary",
                table: "Patients",
                newName: "MedicalHistorySummary");

            migrationBuilder.RenameColumn(
                name: "EncryptedDateOfBirth",
                table: "Patients",
                newName: "DateOfBirth");
        }
    }
}
