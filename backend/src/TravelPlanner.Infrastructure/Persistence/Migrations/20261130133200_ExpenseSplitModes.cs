using System.Collections.Generic;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace TravelPlanner.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class ExpenseSplitModes : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "split_mode",
                table: "expenses",
                type: "character varying(10)",
                maxLength: 10,
                nullable: false,
                defaultValue: "Equal");

            migrationBuilder.AddColumn<List<decimal>>(
                name: "split_weights",
                table: "expenses",
                type: "numeric[]",
                nullable: false,
                // Le spese esistenti sono in parti uguali: nessuna quota.
                defaultValueSql: "'{}'");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "split_mode",
                table: "expenses");

            migrationBuilder.DropColumn(
                name: "split_weights",
                table: "expenses");
        }
    }
}
