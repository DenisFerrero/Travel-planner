using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace TravelPlanner.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class Diary : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<bool>(
                name: "include_diary",
                table: "trip_memories",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "visited_at",
                table: "stops",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "visited_by_user_id",
                table: "stops",
                type: "uuid",
                nullable: true);

            migrationBuilder.CreateTable(
                name: "diary_entries",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    trip_id = table.Column<Guid>(type: "uuid", nullable: false),
                    day_id = table.Column<Guid>(type: "uuid", nullable: false),
                    user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    text = table.Column<string>(type: "character varying(2000)", maxLength: 2000, nullable: false),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    updated_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_diary_entries", x => x.id);
                    table.ForeignKey(
                        name: "fk_diary_entries_trip_days_day_id",
                        column: x => x.day_id,
                        principalTable: "trip_days",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_diary_entries_trips_trip_id",
                        column: x => x.trip_id,
                        principalTable: "trips",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_diary_entries_users_user_id",
                        column: x => x.user_id,
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "stop_reviews",
                columns: table => new
                {
                    stop_id = table.Column<Guid>(type: "uuid", nullable: false),
                    user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    trip_id = table.Column<Guid>(type: "uuid", nullable: false),
                    rating = table.Column<int>(type: "integer", nullable: false),
                    comment = table.Column<string>(type: "character varying(280)", maxLength: 280, nullable: true),
                    updated_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_stop_reviews", x => new { x.stop_id, x.user_id });
                    table.ForeignKey(
                        name: "fk_stop_reviews_stops_stop_id",
                        column: x => x.stop_id,
                        principalTable: "stops",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_stop_reviews_trips_trip_id",
                        column: x => x.trip_id,
                        principalTable: "trips",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_stop_reviews_users_user_id",
                        column: x => x.user_id,
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "ix_stops_visited_by_user_id",
                table: "stops",
                column: "visited_by_user_id");

            migrationBuilder.CreateIndex(
                name: "ix_diary_entries_day_id",
                table: "diary_entries",
                column: "day_id");

            migrationBuilder.CreateIndex(
                name: "ix_diary_entries_trip_id_day_id_created_at",
                table: "diary_entries",
                columns: new[] { "trip_id", "day_id", "created_at" });

            migrationBuilder.CreateIndex(
                name: "ix_diary_entries_user_id",
                table: "diary_entries",
                column: "user_id");

            migrationBuilder.CreateIndex(
                name: "ix_stop_reviews_trip_id",
                table: "stop_reviews",
                column: "trip_id");

            migrationBuilder.CreateIndex(
                name: "ix_stop_reviews_user_id",
                table: "stop_reviews",
                column: "user_id");

            migrationBuilder.AddForeignKey(
                name: "fk_stops_users_visited_by_user_id",
                table: "stops",
                column: "visited_by_user_id",
                principalTable: "users",
                principalColumn: "id",
                onDelete: ReferentialAction.SetNull);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "fk_stops_users_visited_by_user_id",
                table: "stops");

            migrationBuilder.DropTable(
                name: "diary_entries");

            migrationBuilder.DropTable(
                name: "stop_reviews");

            migrationBuilder.DropIndex(
                name: "ix_stops_visited_by_user_id",
                table: "stops");

            migrationBuilder.DropColumn(
                name: "include_diary",
                table: "trip_memories");

            migrationBuilder.DropColumn(
                name: "visited_at",
                table: "stops");

            migrationBuilder.DropColumn(
                name: "visited_by_user_id",
                table: "stops");
        }
    }
}
