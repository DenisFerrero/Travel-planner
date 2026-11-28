using TravelPlanner.Infrastructure;
using TravelPlanner.Infrastructure.Persistence;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddOpenApi();
builder.Services.AddInfrastructure(builder.Configuration);
builder.Services.AddHealthChecks()
    .AddDbContextCheck<AppDbContext>("database");

var app = builder.Build();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

app.MapHealthChecks("/health");

app.MapGet("/api/version", () => new { name = "TravelPlanner.Api", version = typeof(Program).Assembly.GetName().Version?.ToString() })
    .WithName("GetVersion");

app.Run();

public partial class Program;
