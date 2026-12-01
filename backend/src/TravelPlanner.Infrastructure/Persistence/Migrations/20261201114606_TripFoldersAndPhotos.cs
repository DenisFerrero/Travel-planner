using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace TravelPlanner.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class TripFoldersAndPhotos : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateSequence<int>(
                name: "trip_numbers");

            migrationBuilder.AddColumn<int>(
                name: "number",
                table: "trips",
                type: "integer",
                nullable: false,
                defaultValueSql: "nextval('trip_numbers')");

            // I viaggi esistenti si numerano in ordine di creazione; i nuovi proseguono da lì.
            migrationBuilder.Sql("""
                UPDATE trips t SET number = o.n
                FROM (SELECT id, row_number() OVER (ORDER BY created_at, id) AS n FROM trips) o
                WHERE t.id = o.id;
                SELECT setval('trip_numbers', COALESCE((SELECT max(number) FROM trips), 0) + 1, false);
                """);

            migrationBuilder.AddColumn<string>(
                name: "photo_album_name",
                table: "trips",
                type: "character varying(200)",
                maxLength: 200,
                nullable: true);

            migrationBuilder.AddColumn<bool>(
                name: "photos_by_person",
                table: "trips",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.CreateTable(
                name: "trip_photos",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    trip_id = table.Column<Guid>(type: "uuid", nullable: false),
                    asset_id = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    uploaded_by_user_id = table.Column<Guid>(type: "uuid", nullable: true),
                    day_id = table.Column<Guid>(type: "uuid", nullable: true),
                    stop_id = table.Column<Guid>(type: "uuid", nullable: true),
                    location_derived = table.Column<bool>(type: "boolean", nullable: false),
                    applied_description = table.Column<string>(type: "character varying(2000)", maxLength: 2000, nullable: true),
                    applied_tags = table.Column<string>(type: "character varying(4000)", maxLength: 4000, nullable: true),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_trip_photos", x => x.id);
                    table.ForeignKey(
                        name: "fk_trip_photos_stops_stop_id",
                        column: x => x.stop_id,
                        principalTable: "stops",
                        principalColumn: "id",
                        onDelete: ReferentialAction.SetNull);
                    table.ForeignKey(
                        name: "fk_trip_photos_trip_days_day_id",
                        column: x => x.day_id,
                        principalTable: "trip_days",
                        principalColumn: "id",
                        onDelete: ReferentialAction.SetNull);
                    table.ForeignKey(
                        name: "fk_trip_photos_trips_trip_id",
                        column: x => x.trip_id,
                        principalTable: "trips",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_trip_photos_users_uploaded_by_user_id",
                        column: x => x.uploaded_by_user_id,
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.SetNull);
                });

            migrationBuilder.CreateIndex(
                name: "ix_trips_number",
                table: "trips",
                column: "number",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_trip_photos_day_id",
                table: "trip_photos",
                column: "day_id");

            migrationBuilder.CreateIndex(
                name: "ix_trip_photos_stop_id",
                table: "trip_photos",
                column: "stop_id");

            migrationBuilder.CreateIndex(
                name: "ix_trip_photos_trip_id_asset_id",
                table: "trip_photos",
                columns: new[] { "trip_id", "asset_id" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_trip_photos_uploaded_by_user_id",
                table: "trip_photos",
                column: "uploaded_by_user_id");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "trip_photos");

            migrationBuilder.DropIndex(
                name: "ix_trips_number",
                table: "trips");

            migrationBuilder.DropColumn(
                name: "number",
                table: "trips");

            migrationBuilder.DropColumn(
                name: "photo_album_name",
                table: "trips");

            migrationBuilder.DropColumn(
                name: "photos_by_person",
                table: "trips");

            migrationBuilder.DropSequence(
                name: "trip_numbers");
        }
    }
}
