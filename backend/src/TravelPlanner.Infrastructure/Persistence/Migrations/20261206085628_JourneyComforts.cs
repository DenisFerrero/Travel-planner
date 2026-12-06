using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace TravelPlanner.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class JourneyComforts : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "place",
                table: "notifications",
                type: "character varying(200)",
                maxLength: 200,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "opening_hours",
                table: "journey_legs",
                type: "character varying(200)",
                maxLength: 200,
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "paired_leg_id",
                table: "journey_legs",
                type: "uuid",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "parking_level",
                table: "journey_legs",
                type: "character varying(30)",
                maxLength: 30,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "parking_note",
                table: "journey_legs",
                type: "character varying(500)",
                maxLength: 500,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "parking_spot",
                table: "journey_legs",
                type: "character varying(30)",
                maxLength: 30,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "parking_ticket",
                table: "journey_legs",
                type: "character varying(50)",
                maxLength: 50,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "rate",
                table: "journey_legs",
                type: "character varying(200)",
                maxLength: 200,
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "journey_leg_id",
                table: "expenses",
                type: "uuid",
                nullable: true);

            migrationBuilder.CreateIndex(
                name: "ix_expenses_journey_leg_id",
                table: "expenses",
                column: "journey_leg_id");

            migrationBuilder.AddForeignKey(
                name: "fk_expenses_journey_legs_journey_leg_id",
                table: "expenses",
                column: "journey_leg_id",
                principalTable: "journey_legs",
                principalColumn: "id",
                onDelete: ReferentialAction.SetNull);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "fk_expenses_journey_legs_journey_leg_id",
                table: "expenses");

            migrationBuilder.DropIndex(
                name: "ix_expenses_journey_leg_id",
                table: "expenses");

            migrationBuilder.DropColumn(
                name: "place",
                table: "notifications");

            migrationBuilder.DropColumn(
                name: "opening_hours",
                table: "journey_legs");

            migrationBuilder.DropColumn(
                name: "paired_leg_id",
                table: "journey_legs");

            migrationBuilder.DropColumn(
                name: "parking_level",
                table: "journey_legs");

            migrationBuilder.DropColumn(
                name: "parking_note",
                table: "journey_legs");

            migrationBuilder.DropColumn(
                name: "parking_spot",
                table: "journey_legs");

            migrationBuilder.DropColumn(
                name: "parking_ticket",
                table: "journey_legs");

            migrationBuilder.DropColumn(
                name: "rate",
                table: "journey_legs");

            migrationBuilder.DropColumn(
                name: "journey_leg_id",
                table: "expenses");
        }
    }
}
