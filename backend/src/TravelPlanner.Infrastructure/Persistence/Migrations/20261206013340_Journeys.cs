using System;
using System.Collections.Generic;
using Microsoft.EntityFrameworkCore.Migrations;
using NetTopologySuite.Geometries;

#nullable disable

namespace TravelPlanner.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class Journeys : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "fk_attachments_transfers_transfer_id",
                table: "attachments");

            // Gli spostamenti di prima spariscono (nessuno ha ancora installato): i documenti restano senza collegamento.
            migrationBuilder.Sql("UPDATE attachments SET transfer_id = NULL;");

            migrationBuilder.DropTable(
                name: "transfers");

            migrationBuilder.RenameColumn(
                name: "transfer_id",
                table: "attachments",
                newName: "journey_leg_id");

            migrationBuilder.RenameIndex(
                name: "ix_attachments_transfer_id",
                table: "attachments",
                newName: "ix_attachments_journey_leg_id");

            migrationBuilder.AddColumn<string>(
                name: "home",
                table: "users",
                type: "jsonb",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "journey_defaults",
                table: "trips",
                type: "jsonb",
                nullable: true);

            migrationBuilder.CreateTable(
                name: "journeys",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    trip_id = table.Column<Guid>(type: "uuid", nullable: false),
                    title = table.Column<string>(type: "character varying(120)", maxLength: 120, nullable: true),
                    notes = table.Column<string>(type: "character varying(4000)", maxLength: 4000, nullable: true),
                    date = table.Column<DateOnly>(type: "date", nullable: false),
                    meeting_note = table.Column<string>(type: "character varying(300)", maxLength: 300, nullable: true),
                    meeting_time = table.Column<TimeOnly>(type: "time without time zone", nullable: true),
                    placement_day_id = table.Column<Guid>(type: "uuid", nullable: true),
                    placement_after_stop_id = table.Column<Guid>(type: "uuid", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_journeys", x => x.id);
                    table.ForeignKey(
                        name: "fk_journeys_trips_trip_id",
                        column: x => x.trip_id,
                        principalTable: "trips",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "journey_legs",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    journey_id = table.Column<Guid>(type: "uuid", nullable: false),
                    sort_order = table.Column<int>(type: "integer", nullable: false),
                    kind = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                    from_name = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                    from_location = table.Column<Point>(type: "geography (point, 4326)", nullable: true),
                    from_address = table.Column<string>(type: "character varying(300)", maxLength: 300, nullable: true),
                    from_time_zone = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    from_home_user_id = table.Column<Guid>(type: "uuid", nullable: true),
                    to_name = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                    to_location = table.Column<Point>(type: "geography (point, 4326)", nullable: true),
                    to_address = table.Column<string>(type: "character varying(300)", maxLength: 300, nullable: true),
                    to_time_zone = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    to_home_user_id = table.Column<Guid>(type: "uuid", nullable: true),
                    passenger_ids = table.Column<List<Guid>>(type: "uuid[]", nullable: false),
                    driver_id = table.Column<Guid>(type: "uuid", nullable: true),
                    departure_date = table.Column<DateOnly>(type: "date", nullable: true),
                    departure_time = table.Column<TimeOnly>(type: "time without time zone", nullable: true),
                    arrival_date = table.Column<DateOnly>(type: "date", nullable: true),
                    arrival_time = table.Column<TimeOnly>(type: "time without time zone", nullable: true),
                    carrier = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: true),
                    number = table.Column<string>(type: "character varying(30)", maxLength: 30, nullable: true),
                    booking_code = table.Column<string>(type: "character varying(50)", maxLength: 50, nullable: true),
                    seats = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: true),
                    terminal = table.Column<string>(type: "character varying(50)", maxLength: 50, nullable: true),
                    notes = table.Column<string>(type: "character varying(4000)", maxLength: 4000, nullable: true),
                    advance_minutes = table.Column<int>(type: "integer", nullable: true),
                    exit_minutes = table.Column<int>(type: "integer", nullable: true),
                    min_connection_minutes = table.Column<int>(type: "integer", nullable: true),
                    checked_baggage = table.Column<bool>(type: "boolean", nullable: false),
                    delay_minutes = table.Column<int>(type: "integer", nullable: false),
                    duration_minutes = table.Column<int>(type: "integer", nullable: true),
                    shuttle = table.Column<bool>(type: "boolean", nullable: false),
                    shuttle_minutes = table.Column<int>(type: "integer", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_journey_legs", x => x.id);
                    table.ForeignKey(
                        name: "fk_journey_legs_journeys_journey_id",
                        column: x => x.journey_id,
                        principalTable: "journeys",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "ix_journey_legs_journey_id_sort_order",
                table: "journey_legs",
                columns: new[] { "journey_id", "sort_order" });

            migrationBuilder.CreateIndex(
                name: "ix_journeys_trip_id_date",
                table: "journeys",
                columns: new[] { "trip_id", "date" });

            migrationBuilder.AddForeignKey(
                name: "fk_attachments_journey_legs_journey_leg_id",
                table: "attachments",
                column: "journey_leg_id",
                principalTable: "journey_legs",
                principalColumn: "id",
                onDelete: ReferentialAction.SetNull);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "fk_attachments_journey_legs_journey_leg_id",
                table: "attachments");

            migrationBuilder.DropTable(
                name: "journey_legs");

            migrationBuilder.DropTable(
                name: "journeys");

            migrationBuilder.DropColumn(
                name: "home",
                table: "users");

            migrationBuilder.DropColumn(
                name: "journey_defaults",
                table: "trips");

            migrationBuilder.RenameColumn(
                name: "journey_leg_id",
                table: "attachments",
                newName: "transfer_id");

            migrationBuilder.RenameIndex(
                name: "ix_attachments_journey_leg_id",
                table: "attachments",
                newName: "ix_attachments_transfer_id");

            migrationBuilder.CreateTable(
                name: "transfers",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    arrival_date = table.Column<DateOnly>(type: "date", nullable: false),
                    arrival_time = table.Column<TimeOnly>(type: "time without time zone", nullable: false),
                    arrival_time_zone = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    booking_code = table.Column<string>(type: "character varying(50)", maxLength: 50, nullable: true),
                    carrier = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: true),
                    departure_date = table.Column<DateOnly>(type: "date", nullable: false),
                    departure_time = table.Column<TimeOnly>(type: "time without time zone", nullable: false),
                    departure_time_zone = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    from_address = table.Column<string>(type: "character varying(300)", maxLength: 300, nullable: true),
                    from_location = table.Column<Point>(type: "geography (point, 4326)", nullable: false),
                    from_name = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                    kind = table.Column<string>(type: "character varying(10)", maxLength: 10, nullable: false),
                    notes = table.Column<string>(type: "character varying(4000)", maxLength: 4000, nullable: true),
                    number = table.Column<string>(type: "character varying(30)", maxLength: 30, nullable: true),
                    passenger_ids = table.Column<List<Guid>>(type: "uuid[]", nullable: false),
                    seats = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: true),
                    to_address = table.Column<string>(type: "character varying(300)", maxLength: 300, nullable: true),
                    to_location = table.Column<Point>(type: "geography (point, 4326)", nullable: false),
                    to_name = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                    trip_id = table.Column<Guid>(type: "uuid", nullable: false)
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
    }
}
