using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace TravelPlanner.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class JourneyDayOfTravel : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "documents",
                table: "users",
                type: "jsonb",
                nullable: false,
                defaultValue: "[]");

            migrationBuilder.AddColumn<string>(
                name: "baggage_allowance",
                table: "journey_legs",
                type: "character varying(200)",
                maxLength: 200,
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "check_in_hours",
                table: "journey_legs",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "check_in_url",
                table: "journey_legs",
                type: "character varying(500)",
                maxLength: 500,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "done_by",
                table: "journey_legs",
                type: "jsonb",
                nullable: false,
                defaultValue: "{}");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "documents",
                table: "users");

            migrationBuilder.DropColumn(
                name: "baggage_allowance",
                table: "journey_legs");

            migrationBuilder.DropColumn(
                name: "check_in_hours",
                table: "journey_legs");

            migrationBuilder.DropColumn(
                name: "check_in_url",
                table: "journey_legs");

            migrationBuilder.DropColumn(
                name: "done_by",
                table: "journey_legs");
        }
    }
}
