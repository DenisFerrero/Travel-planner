using System;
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

            migrationBuilder.CreateTable(
                name: "journey_leg_progress",
                columns: table => new
                {
                    leg_id = table.Column<Guid>(type: "uuid", nullable: false),
                    user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    done_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_journey_leg_progress", x => new { x.leg_id, x.user_id });
                    table.ForeignKey(
                        name: "fk_journey_leg_progress_journey_legs_leg_id",
                        column: x => x.leg_id,
                        principalTable: "journey_legs",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_journey_leg_progress_users_user_id",
                        column: x => x.user_id,
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "travel_documents",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    kind = table.Column<string>(type: "character varying(30)", maxLength: 30, nullable: false),
                    country = table.Column<string>(type: "character varying(2)", maxLength: 2, nullable: false),
                    expires_on = table.Column<DateOnly>(type: "date", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_travel_documents", x => x.id);
                    table.ForeignKey(
                        name: "fk_travel_documents_users_user_id",
                        column: x => x.user_id,
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "ix_journey_leg_progress_user_id",
                table: "journey_leg_progress",
                column: "user_id");

            migrationBuilder.CreateIndex(
                name: "ix_travel_documents_user_id_expires_on",
                table: "travel_documents",
                columns: new[] { "user_id", "expires_on" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "journey_leg_progress");

            migrationBuilder.DropTable(
                name: "travel_documents");

            migrationBuilder.DropColumn(
                name: "baggage_allowance",
                table: "journey_legs");

            migrationBuilder.DropColumn(
                name: "check_in_hours",
                table: "journey_legs");

            migrationBuilder.DropColumn(
                name: "check_in_url",
                table: "journey_legs");
        }
    }
}
