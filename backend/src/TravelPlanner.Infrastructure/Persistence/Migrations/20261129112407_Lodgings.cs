using System;
using Microsoft.EntityFrameworkCore.Migrations;
using NetTopologySuite.Geometries;

#nullable disable

namespace TravelPlanner.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class Lodgings : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "end_anchor",
                table: "trip_days",
                type: "jsonb",
                nullable: false,
                defaultValueSql: "'{\"kind\":\"Auto\"}'::jsonb");

            migrationBuilder.AddColumn<string>(
                name: "start_anchor",
                table: "trip_days",
                type: "jsonb",
                nullable: false,
                defaultValueSql: "'{\"kind\":\"Auto\"}'::jsonb");

            migrationBuilder.CreateTable(
                name: "lodgings",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    trip_id = table.Column<Guid>(type: "uuid", nullable: false),
                    place_id = table.Column<Guid>(type: "uuid", nullable: true),
                    name = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                    location = table.Column<Point>(type: "geography (point, 4326)", nullable: false),
                    address = table.Column<string>(type: "character varying(300)", maxLength: 300, nullable: true),
                    check_in = table.Column<DateOnly>(type: "date", nullable: false),
                    nights = table.Column<int>(type: "integer", nullable: false),
                    notes = table.Column<string>(type: "character varying(4000)", maxLength: 4000, nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_lodgings", x => x.id);
                    table.ForeignKey(
                        name: "fk_lodgings_places_place_id",
                        column: x => x.place_id,
                        principalTable: "places",
                        principalColumn: "id",
                        onDelete: ReferentialAction.SetNull);
                    table.ForeignKey(
                        name: "fk_lodgings_trips_trip_id",
                        column: x => x.trip_id,
                        principalTable: "trips",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "ix_lodgings_place_id",
                table: "lodgings",
                column: "place_id");

            migrationBuilder.CreateIndex(
                name: "ix_lodgings_trip_id_check_in",
                table: "lodgings",
                columns: new[] { "trip_id", "check_in" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "lodgings");

            migrationBuilder.DropColumn(
                name: "end_anchor",
                table: "trip_days");

            migrationBuilder.DropColumn(
                name: "start_anchor",
                table: "trip_days");
        }
    }
}
