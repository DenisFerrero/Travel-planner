using System;
using System.Collections.Generic;
using Microsoft.EntityFrameworkCore.Migrations;
using NetTopologySuite.Geometries;

#nullable disable

namespace TravelPlanner.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class Transfers : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<Guid>(
                name: "transfer_id",
                table: "attachments",
                type: "uuid",
                nullable: true);

            migrationBuilder.CreateTable(
                name: "transfers",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    trip_id = table.Column<Guid>(type: "uuid", nullable: false),
                    kind = table.Column<string>(type: "character varying(10)", maxLength: 10, nullable: false),
                    from_name = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                    from_location = table.Column<Point>(type: "geography (point, 4326)", nullable: false),
                    from_address = table.Column<string>(type: "character varying(300)", maxLength: 300, nullable: true),
                    to_name = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                    to_location = table.Column<Point>(type: "geography (point, 4326)", nullable: false),
                    to_address = table.Column<string>(type: "character varying(300)", maxLength: 300, nullable: true),
                    departure_date = table.Column<DateOnly>(type: "date", nullable: false),
                    departure_time = table.Column<TimeOnly>(type: "time without time zone", nullable: false),
                    departure_time_zone = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    arrival_date = table.Column<DateOnly>(type: "date", nullable: false),
                    arrival_time = table.Column<TimeOnly>(type: "time without time zone", nullable: false),
                    arrival_time_zone = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    carrier = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: true),
                    number = table.Column<string>(type: "character varying(30)", maxLength: 30, nullable: true),
                    booking_code = table.Column<string>(type: "character varying(50)", maxLength: 50, nullable: true),
                    seats = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: true),
                    notes = table.Column<string>(type: "character varying(4000)", maxLength: 4000, nullable: true),
                    passenger_ids = table.Column<List<Guid>>(type: "uuid[]", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_transfers", x => x.id);
                    table.ForeignKey(
                        name: "fk_transfers_trips_trip_id",
                        column: x => x.trip_id,
                        principalTable: "trips",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "ix_attachments_transfer_id",
                table: "attachments",
                column: "transfer_id");

            migrationBuilder.CreateIndex(
                name: "ix_transfers_trip_id_departure_date",
                table: "transfers",
                columns: new[] { "trip_id", "departure_date" });

            migrationBuilder.AddForeignKey(
                name: "fk_attachments_transfers_transfer_id",
                table: "attachments",
                column: "transfer_id",
                principalTable: "transfers",
                principalColumn: "id",
                onDelete: ReferentialAction.SetNull);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "fk_attachments_transfers_transfer_id",
                table: "attachments");

            migrationBuilder.DropTable(
                name: "transfers");

            migrationBuilder.DropIndex(
                name: "ix_attachments_transfer_id",
                table: "attachments");

            migrationBuilder.DropColumn(
                name: "transfer_id",
                table: "attachments");
        }
    }
}
