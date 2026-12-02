using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace TravelPlanner.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class DropMemoriesAndExpensesLink : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "trip_memories");

            migrationBuilder.DropColumn(
                name: "expenses_url",
                table: "trips");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "expenses_url",
                table: "trips",
                type: "character varying(500)",
                maxLength: 500,
                nullable: true);

            migrationBuilder.CreateTable(
                name: "trip_memories",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    created_by_user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    expires_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    include_diary = table.Column<bool>(type: "boolean", nullable: false),
                    include_expenses = table.Column<bool>(type: "boolean", nullable: false),
                    include_map = table.Column<bool>(type: "boolean", nullable: false),
                    include_notes = table.Column<bool>(type: "boolean", nullable: false),
                    include_participants = table.Column<bool>(type: "boolean", nullable: false),
                    include_photos = table.Column<bool>(type: "boolean", nullable: false),
                    language = table.Column<string>(type: "character varying(2)", maxLength: 2, nullable: false),
                    token_hash = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    token_seed = table.Column<Guid>(type: "uuid", nullable: false),
                    trip_id = table.Column<Guid>(type: "uuid", nullable: false),
                    updated_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_trip_memories", x => x.id);
                    table.ForeignKey(
                        name: "fk_trip_memories_trips_trip_id",
                        column: x => x.trip_id,
                        principalTable: "trips",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_trip_memories_users_created_by_user_id",
                        column: x => x.created_by_user_id,
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateIndex(
                name: "ix_trip_memories_created_by_user_id",
                table: "trip_memories",
                column: "created_by_user_id");

            migrationBuilder.CreateIndex(
                name: "ix_trip_memories_token_hash",
                table: "trip_memories",
                column: "token_hash",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_trip_memories_trip_id",
                table: "trip_memories",
                column: "trip_id",
                unique: true);
        }
    }
}
