using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace TravelPlanner.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class SessionsAndChangeLog : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "data",
                table: "trip_changes");

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "made_at",
                table: "trip_changes",
                type: "timestamp with time zone",
                nullable: false,
                defaultValue: new DateTimeOffset(new DateTime(1, 1, 1, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)));

            migrationBuilder.AddColumn<Guid>(
                name: "request_key",
                table: "trip_changes",
                type: "uuid",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "parent_session_id",
                table: "refresh_tokens",
                type: "uuid",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "session_id",
                table: "refresh_tokens",
                type: "uuid",
                nullable: false,
                defaultValue: new Guid("00000000-0000-0000-0000-000000000000"));

            // Dati di prima: ogni persona ha una sola sessione comune (come si comportavano) e le modifiche valgono da quando
            // sono arrivate.
            migrationBuilder.Sql("UPDATE refresh_tokens SET session_id = user_id;");
            migrationBuilder.Sql("UPDATE trip_changes SET made_at = created_at;");

            migrationBuilder.CreateIndex(
                name: "ix_trip_changes_trip_id_request_key",
                table: "trip_changes",
                columns: new[] { "trip_id", "request_key" },
                filter: "request_key IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "ix_refresh_tokens_parent_session_id",
                table: "refresh_tokens",
                column: "parent_session_id");

            migrationBuilder.CreateIndex(
                name: "ix_refresh_tokens_session_id",
                table: "refresh_tokens",
                column: "session_id");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "ix_trip_changes_trip_id_request_key",
                table: "trip_changes");

            migrationBuilder.DropIndex(
                name: "ix_refresh_tokens_parent_session_id",
                table: "refresh_tokens");

            migrationBuilder.DropIndex(
                name: "ix_refresh_tokens_session_id",
                table: "refresh_tokens");

            migrationBuilder.DropColumn(
                name: "made_at",
                table: "trip_changes");

            migrationBuilder.DropColumn(
                name: "request_key",
                table: "trip_changes");

            migrationBuilder.DropColumn(
                name: "parent_session_id",
                table: "refresh_tokens");

            migrationBuilder.DropColumn(
                name: "session_id",
                table: "refresh_tokens");

            migrationBuilder.AddColumn<string>(
                name: "data",
                table: "trip_changes",
                type: "jsonb",
                nullable: true);
        }
    }
}
