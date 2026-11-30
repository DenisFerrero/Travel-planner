using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace TravelPlanner.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class DayDelay : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<Guid>(
                name: "delay_from_stop_id",
                table: "trip_days",
                type: "uuid",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "delay_minutes",
                table: "trip_days",
                type: "integer",
                nullable: false,
                defaultValue: 0);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "delay_from_stop_id",
                table: "trip_days");

            migrationBuilder.DropColumn(
                name: "delay_minutes",
                table: "trip_days");
        }
    }
}
