using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace SynapSight.API.Migrations
{
    /// <inheritdoc />
    public partial class AddCognitiveTests : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "CognitiveTests",
                columns: table => new
                {
                    Id = table.Column<int>(type: "int", nullable: false)
                        .Annotation("SqlServer:Identity", "1, 1"),
                    PatientId = table.Column<int>(type: "int", nullable: false),
                    Timestamp = table.Column<DateTime>(type: "datetime2", nullable: false),
                    Accuracy = table.Column<int>(type: "int", nullable: false),
                    AvgResponseMs = table.Column<int>(type: "int", nullable: false),
                    CorrectCount = table.Column<int>(type: "int", nullable: false),
                    TotalAttempted = table.Column<int>(type: "int", nullable: false),
                    AvgEar = table.Column<double>(type: "float", nullable: false),
                    CompositeTremor = table.Column<double>(type: "float", nullable: false),
                    PitchTremor = table.Column<double>(type: "float", nullable: false),
                    YawTremor = table.Column<double>(type: "float", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_CognitiveTests", x => x.Id);
                    table.ForeignKey(
                        name: "FK_CognitiveTests_Patients_PatientId",
                        column: x => x.PatientId,
                        principalTable: "Patients",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_CognitiveTests_PatientId",
                table: "CognitiveTests",
                column: "PatientId");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "CognitiveTests");
        }
    }
}
