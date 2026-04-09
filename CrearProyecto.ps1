# ============================================================
# SCRIPT: Crear Proyecto TrazabilidadHangfire Completo
# ============================================================

Write-Host "================================================" -ForegroundColor Cyan
Write-Host "  Creando Proyecto TrazabilidadHangfire..." -ForegroundColor Cyan
Write-Host "================================================" -ForegroundColor Cyan

 $projectName = "TrazabilidadHangfire"
 $basePath = "$HOME\Desktop\$projectName"

# Crear estructura de carpetas
 $folders = @(
    "Jobs",
    "Services",
    "Models",
    "Data",
    "Configuration",
    "HealthChecks",
    "Controllers",
    "logs"
)

foreach ($folder in $folders) {
    $path = Join-Path $basePath $folder
    New-Item -ItemType Directory -Force -Path $path | Out-Null
    Write-Host "  ✓ Carpeta: $folder" -ForegroundColor Green
}

# ============================================================
# ARCHIVO: TrazabilidadHangfire.csproj
# ============================================================
 $csproj = @'
<Project Sdk="Microsoft.NET.Sdk.Web">

  <PropertyGroup>
    <TargetFramework>net8.0</TargetFramework>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
    <RootNamespace>TrazabilidadHangfire</RootNamespace>
  </PropertyGroup>

  <ItemGroup>
    <PackageReference Include="Hangfire.AspNetCore" Version="1.8.14" />
    <PackageReference Include="Hangfire.Core" Version="1.8.14" />
    <PackageReference Include="Hangfire.SqlServer" Version="1.8.14" />
    <PackageReference Include="Microsoft.EntityFrameworkCore" Version="8.0.8" />
    <PackageReference Include="Microsoft.EntityFrameworkCore.SqlServer" Version="8.0.8" />
    <PackageReference Include="Microsoft.EntityFrameworkCore.Design" Version="8.0.8">
      <PrivateAssets>all</PrivateAssets>
      <IncludeAssets>runtime; build; native; contentfiles; analyzers; buildtransitive</IncludeAssets>
    </PackageReference>
    <PackageReference Include="Microsoft.Data.SqlClient" Version="5.2.1" />
    <PackageReference Include="MySql.Data" Version="8.4.0" />
    <PackageReference Include="Dapper" Version="2.1.35" />
    <PackageReference Include="Serilog.AspNetCore" Version="8.0.2" />
    <PackageReference Include="Serilog.Sinks.Console" Version="5.0.1" />
    <PackageReference Include="Serilog.Sinks.File" Version="5.0.0" />
    <PackageReference Include="Serilog.Sinks.Seq" Version="8.0.0" />
    <PackageReference Include="Serilog.Exceptions" Version="8.4.0" />
    <PackageReference Include="Serilog.Enrichers.Environment" Version="2.3.0" />
    <PackageReference Include="Serilog.Enrichers.Process" Version="2.0.2" />
    <PackageReference Include="Serilog.Enrichers.Thread" Version="3.1.0" />
    <PackageReference Include="AspNetCore.HealthChecks.UI" Version="8.0.1" />
    <PackageReference Include="AspNetCore.HealthChecks.UI.Client" Version="8.0.1" />
    <PackageReference Include="AspNetCore.HealthChecks.UI.InMemory.Storage" Version="8.0.1" />
    <PackageReference Include="AspNetCore.HealthChecks.SqlServer" Version="8.0.1" />
    <PackageReference Include="AspNetCore.HealthChecks.MySql" Version="8.0.1" />
    <PackageReference Include="Polly" Version="8.4.1" />
  </ItemGroup>

</Project>
'@
Set-Content -Path "$basePath\TrazabilidadHangfire.csproj" -Value $csproj -Encoding UTF8
Write-Host "  ✓ Archivo: TrazabilidadHangfire.csproj" -ForegroundColor Green

# ============================================================
# ARCHIVO: Program.cs
# ============================================================
 $programCs = @'
using Hangfire;
using Microsoft.EntityFrameworkCore;
using Serilog;
using TrazabilidadHangfire.Configuration;
using TrazabilidadHangfire.Data;
using TrazabilidadHangfire.HealthChecks;
using TrazabilidadHangfire.Jobs;
using TrazabilidadHangfire.Services;

var builder = WebApplication.CreateBuilder(args);

// SERILOG
Log.Logger = new LoggerConfiguration()
    .ReadFrom.Configuration(builder.Configuration)
    .Enrich.FromLogContext()
    .Enrich.WithEnvironmentName()
    .Enrich.WithMachineName()
    .Enrich.WithProcessId()
    .Enrich.WithThreadId()
    .Enrich.WithExceptionDetails()
    .CreateLogger();

builder.Host.UseSerilog();

// HANGFIRE
builder.Services.AddHangfire(config => config
    .UseSimpleAssemblyNameTypeSerializer()
    .UseRecommendedSerializerSettings()
    .UseSqlServerStorage(
        builder.Configuration.GetConnectionString("HangfireDb"),
        new Hangfire.SqlServer.SqlServerStorageOptions
        {
            CommandBatchMaxTimeout = TimeSpan.FromMinutes(5),
            SlidingInvisibilityTimeout = TimeSpan.FromMinutes(5),
            QueuePollInterval = TimeSpan.FromSeconds(15),
            UseRecommendedIsolationLevel = true,
            DisableGlobalLocks = true,
            PrepareSchemaIfNecessary = true
        }));

builder.Services.AddHangfireServer(options =>
{
    options.WorkerCount = 1;
    options.ServerName = "Trazabilidad-Server-01";
    options.SchedulePollingInterval = TimeSpan.FromSeconds(30);
    options.Queues = new[] { "trazabilidad", "default" };
});

// ENTITY FRAMEWORK
builder.Services.AddDbContext<AppDbContext>(options =>
    options.UseSqlServer(builder.Configuration.GetConnectionString("AppDb")),
    ServiceLifetime.Scoped);

// SERVICIOS
builder.Services.AddScoped<ITrazabilidadService, TrazabilidadService>();
builder.Services.AddScoped<IAlertService, AlertService>();
builder.Services.AddScoped<IJobLogService, JobLogService>();
builder.Services.AddHttpClient();

// HEALTH CHECKS
builder.Services.AddHealthChecks()
    .AddSqlServer(builder.Configuration.GetConnectionString("TrackDb")!, name: "sqlserver-track", tags: new[] { "db", "sqlserver" })
    .AddMySql(builder.Configuration.GetConnectionString("MySqlDb")!, name: "mysql-web", tags: new[] { "db", "mysql" })
    .AddCheck<TrazabilidadHealthCheck>("trazabilidad-integridad", tags: new[] { "business" });

builder.Services.AddHealthChecksUI().AddInMemoryStorage();

builder.Services.AddControllers();
builder.Services.Configure<ScheduleConfig>(builder.Configuration.GetSection("Schedule"));
builder.Services.Configure<SmtpConfig>(builder.Configuration.GetSection("Smtp"));

var app = builder.Build();

app.UseSerilogRequestLogging();

if (app.Environment.IsDevelopment())
{
    app.UseDeveloperExceptionPage();
}

app.UseHangfireDashboard("/hangfire", new DashboardOptions
{
    DashboardTitle = "Sincronización Trazabilidad",
    AppPath = "/",
    Authorization = new[] { new HangfireAuthorizationFilter() },
    DarkModeEnabled = true,
    StatsPollingInterval = 10000,
    DisplayStorageConnectionString = false
});

app.UseHealthChecksUI(options =>
{
    options.UIPath = "/health-ui";
    options.ApiPath = "/health-api";
});

app.MapHealthChecks("/health", new Microsoft.AspNetCore.Diagnostics.HealthChecks.HealthCheckOptions
{
    ResponseWriter = UIResponseWriter.WriteHealthCheckUIResponse
});

app.MapControllers();

// PROGRAMAR JOBS
using (var scope = app.Services.CreateScope())
{
    var scheduleConfig = scope.ServiceProvider.GetRequiredService<IOptions<ScheduleConfig>>().Value;
    var timeZone = TimeZoneInfo.FindSystemTimeZoneById(scheduleConfig.TimeZone);

    RecurringJob.AddOrUpdate<TrazabilidadJob>(
        "trazabilidad-sincronizacion",
        job => job.EjecutarActualizacionAsync(null),
        scheduleConfig.CronExpression,
        new RecurringJobOptions
        {
            TimeZone = timeZone,
            Queue = "trazabilidad",
            MisfireHandling = MisfireHandlingMode.FireAndContinue
        });

    RecurringJob.AddOrUpdate<VerificacionJob>(
        "trazabilidad-verificacion",
        job => job.VerificarIntegridadAsync(null),
        scheduleConfig.VerificationCronExpression,
        new RecurringJobOptions
        {
            TimeZone = timeZone,
            Queue = "trazabilidad",
            MisfireHandling = MisfireHandlingMode.FireAndContinue
        });

    RecurringJob.AddOrUpdate<LimpiezaLogsJob>(
        "trazabilidad-limpieza-logs",
        job => job.EjecutarLimpiezaAsync(),
        "0 3 * * 0",
        new RecurringJobOptions
        {
            TimeZone = timeZone,
            Queue = "default",
            MisfireHandling = MisfireHandlingMode.Ignore
        });
}

Log.Information("Aplicación TrazabilidadHangfire iniciada correctamente");
Log.Information("Dashboard: /hangfire | Health: /health-ui");

try { app.Run(); }
catch (Exception ex) { Log.Fatal(ex, "La aplicación terminó inesperadamente"); }
finally { Log.CloseAndFlush(); }
'@
Set-Content -Path "$basePath\Program.cs" -Value $programCs -Encoding UTF8
Write-Host "  ✓ Archivo: Program.cs" -ForegroundColor Green

# ============================================================
# ARCHIVO: appsettings.json
# ============================================================
 $appsettings = @'
{
  "ConnectionStrings": {
    "TrackDb": "Server=SERVIDOR_SQL;Database=track;User Id=user;Password=pass;TrustServerCertificate=true;",
    "MySqlDb": "Server=SERVIDOR_MYSQL;Database=web_db;Uid=user;Pwd=pass;AllowLoadLocalInfile=true;",
    "AppDb": "Server=SERVIDOR_SQL;Database=trazabilidad_app;User Id=user;Password=pass;TrustServerCertificate=true;",
    "HangfireDb": "Server=SERVIDOR_SQL;Database=trazabilidad_hangfire;User Id=user;Password=pass;TrustServerCertificate=true;"
  },
  "Schedule": {
    "CronExpression": "0 2,6,10,14,18,22 * * *",
    "VerificationCronExpression": "30 2,6,10,14,18,22 * * *",
    "TimeZone": "Central Standard Time",
    "MaxRetryAttempts": 3,
    "RetryDelaysInSeconds": [300, 600, 900],
    "LogRetentionDays": 90
  },
  "Smtp": {
    "Enabled": true,
    "Host": "smtp.tuempresa.com",
    "Port": 587,
    "UseSsl": true,
    "Username": "sistema@tuempresa.com",
    "Password": "TU_PASSWORD",
    "From": "trazabilidad@tuempresa.com"
  },
  "Alerts": {
    "EmailRecipients": ["operaciones@tuempresa.com", "soporte@tuempresa.com"],
    "SendSuccessNotifications": false
  },
  "Slack": {
    "WebhookUrl": ""
  },
  "Hangfire": {
    "RequireAuthentication": false,
    "AllowedIPs": [],
    "ApiKey": ""
  },
  "Serilog": {
    "MinimumLevel": {
      "Default": "Information",
      "Override": {
        "Microsoft": "Warning",
        "Microsoft.Hosting.Lifetime": "Information",
        "Hangfire": "Information",
        "System": "Warning"
      }
    },
    "WriteTo": [
      { "Name": "Console" },
      {
        "Name": "File",
        "Args": {
          "path": "logs/trazabilidad-.log",
          "rollingInterval": "Day",
          "retainedFileCountLimit": 30
        }
      }
    ],
    "Enrich": ["FromLogContext", "WithExceptionDetails", "WithMachineName"]
  },
  "AllowedHosts": "*"
}
'@
Set-Content -Path "$basePath\appsettings.json" -Value $appsettings -Encoding UTF8
Write-Host "  ✓ Archivo: appsettings.json" -ForegroundColor Green

# ============================================================
# ARCHIVO: appsettings.Development.json
# ============================================================
 $appsettingsDev = @'
{
  "ConnectionStrings": {
    "TrackDb": "Server=localhost;Database=track;Trusted_Connection=true;TrustServerCertificate=true;",
    "MySqlDb": "Server=localhost;Database=web_db;Uid=root;Pwd=;",
    "AppDb": "Server=localhost;Database=trazabilidad_app;Trusted_Connection=true;TrustServerCertificate=true;",
    "HangfireDb": "Server=localhost;Database=trazabilidad_hangfire;Trusted_Connection=true;TrustServerCertificate=true;"
  },
  "Smtp": {
    "Enabled": false
  },
  "Hangfire": {
    "RequireAuthentication": false
  },
  "Serilog": {
    "MinimumLevel": {
      "Default": "Debug",
      "Override": {
        "Microsoft": "Information",
        "Hangfire": "Debug"
      }
    }
  }
}
'@
Set-Content -Path "$basePath\appsettings.Development.json" -Value $appsettingsDev -Encoding UTF8
Write-Host "  ✓ Archivo: appsettings.Development.json" -ForegroundColor Green

# ============================================================
# ARCHIVOS: Jobs/
# ============================================================
 $trazabilidadJob = @'
using Hangfire;
using Serilog;
using TrazabilidadHangfire.Models;
using TrazabilidadHangfire.Services;

namespace TrazabilidadHangfire.Jobs;

public class TrazabilidadJob
{
    private readonly ITrazabilidadService _trazaService;
    private readonly IAlertService _alertService;
    private readonly IJobLogService _jobLogService;
    private readonly IBackgroundJobClient _backgroundJobClient;
    private readonly ILogger _logger;

    public TrazabilidadJob(
        ITrazabilidadService trazaService,
        IAlertService alertService,
        IJobLogService jobLogService,
        IBackgroundJobClient backgroundJobClient,
        ILogger logger)
    {
        _trazaService = trazaService;
        _alertService = alertService;
        _jobLogService = jobLogService;
        _backgroundJobClient = backgroundJobClient;
        _logger = logger;
    }

    [AutomaticRetry(Attempts = 3, DelaysInSeconds = new[] { 300, 600, 900 })]
    public async Task EjecutarActualizacionAsync(DateTime? fecha = null)
    {
        var fechaProcesar = fecha ?? DateTime.Today;
        var correlacionId = Guid.NewGuid().ToString("N")[..8].ToUpper();
        
        _logger.Information("[{CorrelacionId}] Iniciando sincronización para {Fecha}", correlacionId, fechaProcesar.ToString("yyyy-MM-dd"));

        var registro = new EjecucionRegistro
        {
            Id = correlacionId,
            FechaProceso = fechaProcesar,
            TipoEjecucion = "SINCRONIZACION",
            FechaInicio = DateTime.Now,
            Estado = "EN_PROGRESO"
        };

        try
        {
            await _jobLogService.IniciarEjecucionAsync(registro);

            var stopwatch = System.Diagnostics.Stopwatch.StartNew();
            var resultado = await _trazaService.ActualizaTrazaAsync(fechaProcesar);
            stopwatch.Stop();

            registro.FechaFin = DateTime.Now;
            registro.DuracionMs = stopwatch.ElapsedMilliseconds;
            registro.RegistrosLeidos = resultado.RegistrosLeidos;
            registro.RegistrosProcesados = resultado.RegistrosProcesados;
            registro.IntegridadOk = resultado.IntegridadVerificada;

            if (resultado.Exitoso)
            {
                registro.Estado = resultado.IntegridadVerificada ? "COMPLETADO" : "COMPLETADO_CON_ADVERTENCIA";
                registro.Mensaje = resultado.Mensaje ?? "Sincronización exitosa";

                _logger.Information("[{CorrelacionId}] Completada. Leídos: {Leidos}, Procesados: {Procesados}, Integridad: {Integridad}",
                    correlacionId, resultado.RegistrosLeidos, resultado.RegistrosProcesados, resultado.IntegridadVerificada ? "OK" : "FALLIDA");

                if (!resultado.IntegridadVerificada)
                {
                    _backgroundJobClient.Schedule<TrazabilidadJob>(x => x.EjecutarActualizacionAsync(fechaProcesar), TimeSpan.FromMinutes(10), "trazabilidad");
                    await _alertService.SendIntegrityAlertAsync(fechaProcesar, resultado);
                }
            }
            else
            {
                registro.Estado = "ERROR";
                registro.Mensaje = resultado.Error;
                registro.StackTrace = resultado.Excepcion?.StackTrace;

                _backgroundJobClient.Schedule<TrazabilidadJob>(x => x.EjecutarActualizacionAsync(fechaProcesar), TimeSpan.FromMinutes(5), "trazabilidad");
                await _alertService.SendFailureAlertAsync(resultado.Excepcion ?? new Exception(resultado.Error), 0, fechaProcesar);

                throw resultado.Excepcion ?? new Exception(resultado.Error);
            }

            await _jobLogService.CompletarEjecucionAsync(registro);
        }
        catch (Exception ex)
        {
            registro.FechaFin = DateTime.Now;
            registro.Estado = "ERROR";
            registro.Mensaje = ex.Message;
            registro.StackTrace = ex.StackTrace;
            await _jobLogService.CompletarEjecucionAsync(registro);
            throw;
        }
    }

    [AutomaticRetry(Attempts = 1)]
    public async Task ReprocesarFechaAsync(DateTime fecha, string motivo)
    {
        _logger.Information("Re-procesamiento manual para {Fecha}. Motivo: {Motivo}", fecha.ToString("yyyy-MM-dd"), motivo);
        await EjecutarActualizacionAsync(fecha);
    }

    [AutomaticRetry(Attempts = 0)]
    public async Task ReprocesarRangoFechasAsync(DateTime fechaInicio, DateTime fechaFin, string motivo)
    {
        _logger.Information("Re-procesamiento rango: {Inicio} a {Fin}", fechaInicio.ToString("yyyy-MM-dd"), fechaFin.ToString("yyyy-MM-dd"));
        var fechaActual = fechaInicio;
        while (fechaActual <= fechaFin)
        {
            _backgroundJobClient.Enqueue<TrazabilidadJob>(x => x.EjecutarActualizacionAsync(fechaActual), "trazabilidad");
            fechaActual = fechaActual.AddDays(1);
        }
    }
}
'@
Set-Content -Path "$basePath\Jobs\TrazabilidadJob.cs" -Value $trazabilidadJob -Encoding UTF8

 $verificacionJob = @'
using Serilog;
using TrazabilidadHangfire.Models;
using TrazabilidadHangfire.Services;

namespace TrazabilidadHangfire.Jobs;

public class VerificacionJob
{
    private readonly ITrazabilidadService _trazaService;
    private readonly IAlertService _alertService;
    private readonly IJobLogService _jobLogService;
    private readonly ILogger _logger;

    public VerificacionJob(ITrazabilidadService trazaService, IAlertService alertService, IJobLogService jobLogService, ILogger logger)
    {
        _trazaService = trazaService;
        _alertService = alertService;
        _jobLogService = jobLogService;
        _logger = logger;
    }

    [AutomaticRetry(Attempts = 2, DelaysInSeconds = new[] { 60, 120 })]
    public async Task VerificarIntegridadAsync(List<DateTime>? fechas = null)
    {
        var fechasVerificar = fechas ?? new List<DateTime> { DateTime.Today, DateTime.Today.AddDays(-1) };
        var correlacionId = Guid.NewGuid().ToString("N")[..8].ToUpper();
        _logger.Information("[{CorrelacionId}] Iniciando verificación de integridad", correlacionId);

        var registro = new EjecucionRegistro
        {
            Id = correlacionId,
            TipoEjecucion = "VERIFICACION",
            FechaInicio = DateTime.Now,
            Estado = "EN_PROGRESO"
        };

        try
        {
            await _jobLogService.IniciarEjecucionAsync(registro);
            var errores = new List<string>();

            foreach (var fecha in fechasVerificar)
            {
                var resultado = await _trazaService.VerificarIntegridadDetalleAsync(fecha);
                if (!resultado.EsValida)
                {
                    errores.Add($"Fecha {fecha:yyyy-MM-dd}: Origen={resultado.RegistrosOrigen}, Destino={resultado.RegistrosDestino}, Diff={resultado.Diferencia}");
                }
            }

            registro.FechaFin = DateTime.Now;
            registro.DuracionMs = (registro.FechaFin - registro.FechaInicio).Value.TotalMilliseconds;
            registro.IntegridadOk = !errores.Any();

            if (errores.Any())
            {
                registro.Estado = "INTEGRIDAD_FALLIDA";
                registro.Mensaje = string.Join(" | ", errores);
                await _alertService.SendIntegrityAlertMultipleAsync(errores);
            }
            else
            {
                registro.Estado = "COMPLETADO";
                registro.Mensaje = "Todas las verificaciones pasaron";
            }

            await _jobLogService.CompletarEjecucionAsync(registro);
        }
        catch (Exception ex)
        {
            registro.FechaFin = DateTime.Now;
            registro.Estado = "ERROR";
            registro.Mensaje = ex.Message;
            registro.StackTrace = ex.StackTrace;
            await _jobLogService.CompletarEjecucionAsync(registro);
            throw;
        }
    }
}
'@
Set-Content -Path "$basePath\Jobs\VerificacionJob.cs" -Value $verificacionJob -Encoding UTF8

 $limpiezaJob = @'
using Serilog;
using TrazabilidadHangfire.Services;

namespace TrazabilidadHangfire.Jobs;

public class LimpiezaLogsJob
{
    private readonly IJobLogService _jobLogService;
    private readonly ILogger _logger;

    public LimpiezaLogsJob(IJobLogService jobLogService, ILogger logger)
    {
        _jobLogService = jobLogService;
        _logger = logger;
    }

    [AutomaticRetry(Attempts = 1)]
    public async Task EjecutarLimpiezaAsync(int diasRetencion = 90)
    {
        _logger.Information("Iniciando limpieza de logs. Retención: {Dias} días", diasRetencion);
        var registrosEliminados = await _jobLogService.LimpiarRegistrosAntiguosAsync(diasRetencion);
        _logger.Information("Limpieza completada. Eliminados: {Cantidad}", registrosEliminados);
    }
}
'@
Set-Content -Path "$basePath\Jobs\LimpiezaLogsJob.cs" -Value $limpiezaJob -Encoding UTF8
Write-Host "  ✓ Archivos: Jobs/" -ForegroundColor Green

# ============================================================
# ARCHIVOS: Services/
# ============================================================
 $iTrazabilidadService = @'
using TrazabilidadHangfire.Models;

namespace TrazabilidadHangfire.Services;

public interface ITrazabilidadService
{
    Task<ResultadoEjecucion> ActualizaTrazaAsync(DateTime fecha);
    Task<bool> VerificarIntegridadAsync(DateTime fecha);
    Task<ResultadoVerificacion> VerificarIntegridadDetalleAsync(DateTime fecha);
    Task<DashboardStats> ObtenerEstadisticasAsync();
}
'@
Set-Content -Path "$basePath\Services\ITrazabilidadService.cs" -Value $iTrazabilidadService -Encoding UTF8

 $trazabilidadService = @'
using System.Data;
using System.Diagnostics;
using Dapper;
using Microsoft.Data.SqlClient;
using MySql.Data.MySqlClient;
using Serilog;
using TrazabilidadHangfire.Models;

namespace TrazabilidadHangfire.Services;

public class TrazabilidadService : ITrazabilidadService
{
    private readonly IConfiguration _configuration;
    private readonly ILogger _logger;

    public TrazabilidadService(IConfiguration configuration, ILogger logger)
    {
        _configuration = configuration;
        _logger = logger;
    }

    public async Task<ResultadoEjecucion> ActualizaTrazaAsync(DateTime fecha)
    {
        var resultado = new ResultadoEjecucion { FechaProceso = fecha, FechaEjecucion = DateTime.Now };
        var stopwatch = Stopwatch.StartNew();

        try
        {
            var datosTraza = await ObtenerDatosOrigenAsync(fecha);
            resultado.RegistrosLeidos = datosTraza.Count;
            _logger.Information("Leídos {Count} registros de origen", datosTraza.Count);

            if (!datosTraza.Any())
            {
                stopwatch.Stop();
                resultado.TiempoEjecucionMs = stopwatch.ElapsedMilliseconds;
                resultado.Exitoso = true;
                resultado.Mensaje = "No hay registros para procesar";
                return resultado;
            }

            resultado.RegistrosProcesados = await ProcesarDatosDestinoAsync(datosTraza, fecha);
            resultado.IntegridadVerificada = await VerificarIntegridadAsync(fecha);

            stopwatch.Stop();
            resultado.TiempoEjecucionMs = stopwatch.ElapsedMilliseconds;
            resultado.Exitoso = true;
            resultado.Mensaje = $"Procesados {resultado.RegistrosProcesados} registros correctamente";
            return resultado;
        }
        catch (Exception ex)
        {
            stopwatch.Stop();
            resultado.TiempoEjecucionMs = stopwatch.ElapsedMilliseconds;
            resultado.Exitoso = false;
            resultado.Error = ex.Message;
            resultado.Excepcion = ex;
            throw;
        }
    }

    private async Task<List<TrazaDto>> ObtenerDatosOrigenAsync(DateTime fecha)
    {
        var connectionString = _configuration.GetConnectionString("TrackDb");
        await using var connection = new SqlConnection(connectionString);
        await connection.OpenAsync();

        var sql = @"SELECT pti_clave, prod_clave, prod_nombre, prod_nom_ingles, recibo, tipo, prov_clave, prov_nombre,
                    rch_clave, rch_nombre, tbl_clave, tbl_nombre, lote, fecha_cad, fecha_emb, gtin_clave, tarima, etiqueta, pti_fecha
                    FROM tb_det_trazabilidad WHERE CAST(pti_fecha AS DATE) = @Fecha ORDER BY recibo, prod_clave, tarima";

        var datos = await connection.QueryAsync<TrazaDto>(sql, new { Fecha = fecha.Date });
        return datos.ToList();
    }

    private async Task<int> ProcesarDatosDestinoAsync(List<TrazaDto> datos, DateTime fecha)
    {
        var connectionString = _configuration.GetConnectionString("MySqlDb");
        var registrosProcesados = 0;

        await using var connection = new MySqlConnection(connectionString);
        await connection.OpenAsync();
        await using var transaction = await connection.BeginTransactionAsync(IsolationLevel.Serializable);

        try
        {
            var fecEla = fecha.ToString("yyyyMMdd");
            var fecRev = fecha.ToString("yyyy-MM-dd");

            await connection.ExecuteAsync("DELETE FROM producto WHERE fecha_elabora = @FecEla", new { FecEla = fecEla }, transaction);

            var insertSql = @"INSERT INTO producto (codigo, id_gtin, id_producto, descripcion, desc_ingles, tipo, num_lote, tarima, caj_tarima,
                             presentacion, id_proveedor, proveedor, id_rancho, rancho, id_tabla, tabla, variedad, factura, orden_prod,
                             fecha_embarque, fecha_caducidad, fecha_elabora, fecha_rev)
                             VALUES (@Codigo, @IdGtin, @IdProducto, @Descripcion, @DescIngles, @Tipo, @NumLote, @Tarima, @CajTarima, @Presentacion,
                             @IdProveedor, @Proveedor, @IdRancho, @Rancho, @IdTabla, @Tabla, @Variedad, @Factura, @OrdenProd,
                             @FechaEmbarque, @FechaCaducidad, @FechaElabora, @FechaRev)";

            foreach (var lote in datos.GroupBy(x => x.pti_clave?.Trim()).Where(g => !string.IsNullOrEmpty(g.Key)))
            {
                var r = lote.First();
                await connection.ExecuteAsync(insertSql, new
                {
                    Codigo = r.pti_clave?.Trim(), IdGtin = r.gtin_clave?.Trim(), IdProducto = r.prod_clave?.Trim(),
                    Descripcion = r.prod_nombre?.Trim(), DescIngles = r.prod_nom_ingles?.Trim(), Tipo = r.tipo?.Trim(),
                    NumLote = r.lote?.Trim(), Tarima = r.tarima?.Trim(), CajTarima = r.etiqueta?.Trim(), Presentacion = (string?)null,
                    IdProveedor = r.prov_clave?.Trim(), Proveedor = r.prov_nombre?.Trim(), IdRancho = r.rch_clave?.Trim(),
                    Rancho = r.rch_nombre?.Trim(), IdTabla = r.tbl_clave?.Trim(), Tabla = r.tbl_nombre?.Trim(), Variedad = (string?)null,
                    Factura = r.recibo?.Trim(), OrdenProd = (string?)null, FechaEmbarque = r.fecha_emb?.Trim(), FechaCaducidad = (string?)null,
                    FechaElabora = fecEla, FechaRev = fecRev
                }, transaction);
                registrosProcesados++;
            }

            await transaction.CommitAsync();
            return registrosProcesados;
        }
        catch
        {
            await transaction.RollbackAsync();
            throw;
        }
    }

    public async Task<bool> VerificarIntegridadAsync(DateTime fecha)
    {
        try { return (await VerificarIntegridadDetalleAsync(fecha)).EsValida; }
        catch { return false; }
    }

    public async Task<ResultadoVerificacion> VerificarIntegridadDetalleAsync(DateTime fecha)
    {
        var resultado = new ResultadoVerificacion { Fecha = fecha };
        try
        {
            var csMySql = _configuration.GetConnectionString("MySqlDb");
            await using var connMySql = new MySqlConnection(csMySql);
            resultado.RegistrosDestino = await connMySql.ExecuteScalarAsync<int>("SELECT COUNT(*) FROM producto WHERE fecha_elabora = @FecEla", new { FecEla = fecha.ToString("yyyyMMdd") });

            var csSql = _configuration.GetConnectionString("TrackDb");
            await using var connSql = new SqlConnection(csSql);
            resultado.RegistrosOrigen = await connSql.ExecuteScalarAsync<int>("SELECT COUNT(DISTINCT pti_clave) FROM tb_det_trazabilidad WHERE CAST(pti_fecha AS DATE) = @Fecha", new { Fecha = fecha.Date });

            resultado.Diferencia = Math.Abs(resultado.RegistrosOrigen - resultado.RegistrosDestino);
            resultado.EsValida = resultado.Diferencia == 0;
            return resultado;
        }
        catch (Exception ex)
        {
            resultado.EsValida = false;
            resultado.Error = ex.Message;
            return resultado;
        }
    }

    public async Task<DashboardStats> ObtenerEstadisticasAsync()
    {
        var stats = new DashboardStats();
        try
        {
            var cs = _configuration.GetConnectionString("TrackDb");
            await using var conn = new SqlConnection(cs);
            stats.RegistrosHoy = await conn.ExecuteScalarAsync<int>("SELECT COUNT(DISTINCT pti_clave) FROM tb_det_trazabilidad WHERE CAST(pti_fecha AS DATE) = CAST(GETDATE() AS DATE)");
            stats.RegistrosAyer = await conn.ExecuteScalarAsync<int>("SELECT COUNT(DISTINCT pti_clave) FROM tb_det_trazabilidad WHERE CAST(pti_fecha AS DATE) = CAST(DATEADD(DAY, -1, GETDATE()) AS DATE)");
            stats.UltimaFechaConDatos = await conn.ExecuteScalarAsync<DateTime?>("SELECT MAX(CAST(pti_fecha AS DATE)) FROM tb_det_trazabilidad");
        }
        catch { }
        return stats;
    }
}
'@
Set-Content -Path "$basePath\Services\TrazabilidadService.cs" -Value $trazabilidadService -Encoding UTF8

 $iAlertService = @'
using TrazabilidadHangfire.Models;

namespace TrazabilidadHangfire.Services;

public interface IAlertService
{
    Task SendFailureAlertAsync(Exception exception, int retryAttempts, DateTime? fecha = null);
    Task SendIntegrityAlertAsync(DateTime fecha, ResultadoEjecucion? resultado = null);
    Task SendIntegrityAlertMultipleAsync(List<string> errores);
    Task SendSuccessNotificationAsync(DateTime fecha, int registrosProcesados);
}
'@
Set-Content -Path "$basePath\Services\IAlertService.cs" -Value $iAlertService -Encoding UTF8

 $alertService = @'
using System.Net;
using System.Net.Mail;
using System.Text;
using System.Text.Json;
using TrazabilidadHangfire.Models;

namespace TrazabilidadHangfire.Services;

public class AlertService : IAlertService
{
    private readonly IConfiguration _configuration;
    private readonly ILogger _logger;
    private readonly HttpClient _httpClient;

    public AlertService(IConfiguration configuration, ILogger logger, IHttpClientFactory httpClientFactory)
    {
        _configuration = configuration;
        _logger = logger;
        _httpClient = httpClientFactory.CreateClient();
    }

    public async Task SendFailureAlertAsync(Exception exception, int retryAttempts, DateTime? fecha = null)
    {
        try
        {
            var fechaStr = fecha?.ToString("yyyy-MM-dd") ?? DateTime.Today.ToString("yyyy-MM-dd");
            var subject = $"ALERTA: Falló sincronización de trazabilidad ({fechaStr})";
            var body = $"<h2 style='color:red;'>Error en Sincronización</h2><p><strong>Fecha:</strong> {fechaStr}</p><p><strong>Hora:</strong> {DateTime.Now}</p><p><strong>Error:</strong> {WebUtility.HtmlEncode(exception.Message)}</p><pre>{WebUtility.HtmlEncode(exception.StackTrace ?? "")}</pre>";
            await SendEmailAsync(subject, body);
            await SendSlackNotificationAsync(subject, exception.Message, "danger");
        }
        catch (Exception ex) { _logger.Error(ex, "Error al enviar alerta de falla"); }
    }

    public async Task SendIntegrityAlertAsync(DateTime fecha, ResultadoEjecucion? resultado = null)
    {
        try
        {
            var subject = $"ALERTA: Problema de integridad ({fecha:yyyy-MM-dd})";
            var body = $"<h2>Problema de Integridad</h2><p>Fecha: {fecha:yyyy-MM-dd}</p><p>Los conteos de registros no coinciden.</p>";
            await SendEmailAsync(subject, body);
            await SendSlackNotificationAsync(subject, $"Integridad fallida para {fecha:yyyy-MM-dd}", "warning");
        }
        catch (Exception ex) { _logger.Error(ex, "Error al enviar alerta de integridad"); }
    }

    public async Task SendIntegrityAlertMultipleAsync(List<string> errores)
    {
        try
        {
            var subject = "ALERTA: Múltiples problemas de integridad";
            var body = $"<h2>Múltiples Problemas</h2><ul>{string.Join("", errores.Select(e => $"<li>{WebUtility.HtmlEncode(e)}</li>"))}</ul>";
            await SendEmailAsync(subject, body);
        }
        catch (Exception ex) { _logger.Error(ex, "Error al enviar alertas múltiples"); }
    }

    public async Task SendSuccessNotificationAsync(DateTime fecha, int registrosProcesados)
    {
        if (!_configuration.GetValue<bool>("Alerts:SendSuccessNotifications")) return;
        try { await SendEmailAsync($"Sincronización exitosa ({fecha:yyyy-MM-dd})", $"<p>Registros: {registrosProcesados:N0}</p>"); }
        catch { }
    }

    private async Task SendEmailAsync(string subject, string body)
    {
        if (!_configuration.GetValue<bool>("Smtp:Enabled")) return;
        var recipients = _configuration.GetSection("Alerts:EmailRecipients").Get<string[]>() ?? Array.Empty<string>();
        if (!recipients.Any()) return;

        using var client = new SmtpClient(_configuration["Smtp:Host"], _configuration.GetValue<int>("Smtp:Port"));
        client.EnableSsl = _configuration.GetValue<bool>("Smtp:UseSsl");
        client.Credentials = new NetworkCredential(_configuration["Smtp:Username"], _configuration["Smtp:Password"]);
        client.Timeout = 30000;

        using var msg = new MailMessage { From = new MailAddress(_configuration["Smtp:From"] ?? ""), Subject = subject, Body = body, IsBodyHtml = true, Priority = MailPriority.High };
        foreach (var r in recipients.Where(x => !string.IsNullOrWhiteSpace(x))) msg.To.Add(r.Trim());
        await client.SendMailAsync(msg);
    }

    private async Task SendSlackNotificationAsync(string title, string message, string color = "danger")
    {
        var webhookUrl = _configuration["Slack:WebhookUrl"];
        if (string.IsNullOrEmpty(webhookUrl)) return;

        var hexColor = color == "danger" ? "#dc3545" : color == "warning" ? "#ffc107" : "#17a2b8";
        var payload = new { attachments = new[] { new { color = hexColor, title = title, text = message, ts = DateTimeOffset.UtcNow.ToUnixTimeSeconds() } } };
        var content = new StringContent(JsonSerializer.Serialize(payload), Encoding.UTF8, "application/json");
        try { await _httpClient.PostAsync(webhookUrl, content); } catch { }
    }
}
'@
Set-Content -Path "$basePath\Services\AlertService.cs" -Value $alertService -Encoding UTF8

 $iJobLogService = @'
using TrazabilidadHangfire.Data;

namespace TrazabilidadHangfire.Services;

public interface IJobLogService
{
    Task IniciarEjecucionAsync(EjecucionRegistro registro);
    Task CompletarEjecucionAsync(EjecucionRegistro registro);
    Task<int> LimpiarRegistrosAntiguosAsync(int diasRetencion);
    Task<EjecucionRegistro?> ObtenerUltimaEjecucionAsync(string tipoEjecucion);
    Task<List<EjecucionRegistro>> ObtenerEjecucionesAsync(DateTime? fechaInicio, DateTime? fechaFin, string? estado);
}
'@
Set-Content -Path "$basePath\Services\IJobLogService.cs" -Value $iJobLogService -Encoding UTF8

 $jobLogService = @'
using Microsoft.EntityFrameworkCore;
using TrazabilidadHangfire.Data;

namespace TrazabilidadHangfire.Services;

public class JobLogService : IJobLogService
{
    private readonly AppDbContext _context;
    private readonly ILogger _logger;

    public JobLogService(AppDbContext context, ILogger logger)
    {
        _context = context;
        _logger = logger;
    }

    public async Task IniciarEjecucionAsync(EjecucionRegistro registro)
    {
        await _context.Ejecuciones.AddAsync(registro);
        await _context.SaveChangesAsync();
    }

    public async Task CompletarEjecucionAsync(EjecucionRegistro registro)
    {
        var existente = await _context.Ejecuciones.FindAsync(registro.Id);
        if (existente != null)
        {
            existente.FechaFin = registro.FechaFin;
            existente.Estado = registro.Estado;
            existente.Mensaje = registro.Mensaje;
            existente.StackTrace = registro.StackTrace;
            existente.DuracionMs = registro.DuracionMs;
            existente.RegistrosLeidos = registro.RegistrosLeidos;
            existente.RegistrosProcesados = registro.RegistrosProcesados;
            existente.IntegridadOk = registro.IntegridadOk;
            await _context.SaveChangesAsync();
        }
    }

    public async Task<int> LimpiarRegistrosAntiguosAsync(int diasRetencion)
    {
        var fechaCorte = DateTime.Now.AddDays(-diasRetencion);
        var registros = await _context.Ejecuciones.Where(e => e.FechaInicio < fechaCorte).ToListAsync();
        _context.Ejecuciones.RemoveRange(registros);
        await _context.SaveChangesAsync();
        return registros.Count;
    }

    public async Task<EjecucionRegistro?> ObtenerUltimaEjecucionAsync(string tipoEjecucion)
    {
        return await _context.Ejecuciones.Where(e => e.TipoEjecucion == tipoEjecucion).OrderByDescending(e => e.FechaInicio).FirstOrDefaultAsync();
    }

    public async Task<List<EjecucionRegistro>> ObtenerEjecucionesAsync(DateTime? fechaInicio, DateTime? fechaFin, string? estado)
    {
        var query = _context.Ejecuciones.AsQueryable();
        if (fechaInicio.HasValue) query = query.Where(e => e.FechaInicio >= fechaInicio.Value);
        if (fechaFin.HasValue) query = query.Where(e => e.FechaInicio <= fechaFin.Value);
        if (!string.IsNullOrEmpty(estado)) query = query.Where(e => e.Estado == estado);
        return await query.OrderByDescending(e => e.FechaInicio).Take(100).ToListAsync();
    }
}
'@
Set-Content -Path "$basePath\Services\JobLogService.cs" -Value $jobLogService -Encoding UTF8
Write-Host "  ✓ Archivos: Services/" -ForegroundColor Green

# ============================================================
# ARCHIVOS: Models/
# ============================================================
 $trazaDto = @'
namespace TrazabilidadHangfire.Models;

public class TrazaDto
{
    public string? pti_clave { get; set; }
    public string? prod_clave { get; set; }
    public string? prod_nombre { get; set; }
    public string? prod_nom_ingles { get; set; }
    public string? recibo { get; set; }
    public string? tipo { get; set; }
    public string? prov_clave { get; set; }
    public string? prov_nombre { get; set; }
    public string? rch_clave { get; set; }
    public string? rch_nombre { get; set; }
    public string? tbl_clave { get; set; }
    public string? tbl_nombre { get; set; }
    public string? lote { get; set; }
    public string? fecha_cad { get; set; }
    public string? fecha_emb { get; set; }
    public string? gtin_clave { get; set; }
    public string? tarima { get; set; }
    public string? etiqueta { get; set; }
    public DateTime? pti_fecha { get; set; }
}
'@
Set-Content -Path "$basePath\Models\TrazaDto.cs" -Value $trazaDto -Encoding UTF8

 $resultadoEjecucion = @'
namespace TrazabilidadHangfire.Models;

public class ResultadoEjecucion
{
    public bool Exitoso { get; set; }
    public string? Mensaje { get; set; }
    public string? Error { get; set; }
    public Exception? Excepcion { get; set; }
    public int RegistrosLeidos { get; set; }
    public int RegistrosProcesados { get; set; }
    public bool IntegridadVerificada { get; set; }
    public long TiempoEjecucionMs { get; set; }
    public DateTime FechaEjecucion { get; set; }
    public DateTime FechaProceso { get; set; }
}

public class ResultadoVerificacion
{
    public DateTime Fecha { get; set; }
    public int RegistrosOrigen { get; set; }
    public int RegistrosDestino { get; set; }
    public int Diferencia { get; set; }
    public bool EsValida { get; set; }
    public string? Error { get; set; }
}

public class DashboardStats
{
    public int RegistrosHoy { get; set; }
    public int RegistrosAyer { get; set; }
    public DateTime? UltimaFechaConDatos { get; set; }
}
'@
Set-Content -Path "$basePath\Models\ResultadoEjecucion.cs" -Value $resultadoEjecucion -Encoding UTF8
Write-Host "  ✓ Archivos: Models/" -ForegroundColor Green

# ============================================================
# ARCHIVOS: Data/
# ============================================================
 $ejecucionRegistro = @'
using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace TrazabilidadHangfire.Data;

[Table("ejecucion_registros")]
public class EjecucionRegistro
{
    [Key]
    [Column("id")]
    [MaxLength(20)]
    public string Id { get; set; } = Guid.NewGuid().ToString("N")[..20];

    [Column("fecha_proceso", TypeName = "date")]
    public DateTime FechaProceso { get; set; }

    [Required]
    [Column("tipo_ejecucion")]
    [MaxLength(50)]
    public string TipoEjecucion { get; set; } = "SINCRONIZACION";

    [Required]
    [Column("estado")]
    [MaxLength(30)]
    public string Estado { get; set; } = "EN_PROGRESO";

    [Column("fecha_inicio")]
    public DateTime FechaInicio { get; set; }

    [Column("fecha_fin")]
    public DateTime? FechaFin { get; set; }

    [Column("duracion_ms")]
    public double? DuracionMs { get; set; }

    [Column("registros_leidos")]
    public int RegistrosLeidos { get; set; }

    [Column("registros_procesados")]
    public int RegistrosProcesados { get; set; }

    [Column("integridad_ok")]
    public bool? IntegridadOk { get; set; }

    [Column("mensaje")]
    [MaxLength(1000)]
    public string? Mensaje { get; set; }

    [Column("stack_trace")]
    public string? StackTrace { get; set; }
}
'@
Set-Content -Path "$basePath\Data\EjecucionRegistro.cs" -Value $ejecucionRegistro -Encoding UTF8

 $appDbContext = @'
using Microsoft.EntityFrameworkCore;

namespace TrazabilidadHangfire.Data;

public class AppDbContext : DbContext
{
    public AppDbContext(DbContextOptions<AppDbContext> options) : base(options) { }

    public DbSet<EjecucionRegistro> Ejecuciones => Set<EjecucionRegistro>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);
        modelBuilder.Entity<EjecucionRegistro>(entity =>
        {
            entity.ToTable("ejecucion_registros");
            entity.HasKey(e => e.Id);
            entity.Property(e => e.Id).HasMaxLength(20).ValueGeneratedNever();
            entity.Property(e => e.TipoEjecucion).HasMaxLength(50).IsRequired();
            entity.Property(e => e.Estado).HasMaxLength(30).IsRequired();
            entity.Property(e => e.Mensaje).HasMaxLength(1000);
            entity.HasIndex(e => e.FechaProceso);
            entity.HasIndex(e => e.TipoEjecucion);
            entity.HasIndex(e => e.Estado);
            entity.HasIndex(e => e.FechaInicio);
        });
    }
}
'@
Set-Content -Path "$basePath\Data\AppDbContext.cs" -Value $appDbContext -Encoding UTF8

 $appDbContextFactory = @'
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace TrazabilidadHangfire.Data;

public class AppDbContextFactory : IDesignTimeDbContextFactory<AppDbContext>
{
    public AppDbContext CreateDbContext(string[] args)
    {
        var optionsBuilder = new DbContextOptionsBuilder<AppDbContext>();
        optionsBuilder.UseSqlServer("Server=localhost;Database=trazabilidad_app;Trusted_Connection=true;TrustServerCertificate=true;");
        return new AppDbContext(optionsBuilder.Options);
    }
}
'@
Set-Content -Path "$basePath\Data\AppDbContextFactory.cs" -Value $appDbContextFactory -Encoding UTF8
Write-Host "  ✓ Archivos: Data/" -ForegroundColor Green

# ============================================================
# ARCHIVOS: Configuration/
# ============================================================
 $scheduleConfig = @'
namespace TrazabilidadHangfire.Configuration;

public class ScheduleConfig
{
    public string CronExpression { get; set; } = "0 2,6,10,14,18,22 * * *";
    public string VerificationCronExpression { get; set; } = "30 2,6,10,14,18,22 * * *";
    public string TimeZone { get; set; } = "Central Standard Time";
    public int MaxRetryAttempts { get; set; } = 3;
    public int[] RetryDelaysInSeconds { get; set; } = { 300, 600, 900 };
    public int LogRetentionDays { get; set; } = 90;
}
'@
Set-Content -Path "$basePath\Configuration\ScheduleConfig.cs" -Value $scheduleConfig -Encoding UTF8

 $smtpConfig = @'
namespace TrazabilidadHangfire.Configuration;

public class SmtpConfig
{
    public bool Enabled { get; set; } = true;
    public string Host { get; set; } = "smtp.company.com";
    public int Port { get; set; } = 587;
    public bool UseSsl { get; set; } = true;
    public string Username { get; set; } = "";
    public string Password { get; set; } = "";
    public string From { get; set; } = "system@company.com";
}
'@
Set-Content -Path "$basePath\Configuration\SmtpConfig.cs" -Value $smtpConfig -Encoding UTF8

 $hangfireAuth = @'
using Hangfire.Dashboard;

namespace TrazabilidadHangfire.Configuration;

public class HangfireAuthorizationFilter : IDashboardAuthorizationFilter
{
    private readonly IConfiguration _configuration;

    public HangfireAuthorizationFilter(IConfiguration configuration)
    {
        _configuration = configuration;
    }

    public bool Authorize(DashboardContext context)
    {
        var httpContext = context.GetHttpContext();
        var env = _configuration["ASPNETCORE_ENVIRONMENT"];

        if (string.Equals(env, "Development", StringComparison.OrdinalIgnoreCase))
            return true;

        if (!_configuration.GetValue<bool>("Hangfire:RequireAuthentication"))
            return true;

        var allowedIps = _configuration.GetSection("Hangfire:AllowedIPs").Get<string[]>();
        if (allowedIps != null && allowedIps.Any())
        {
            var remoteIp = httpContext.Connection.RemoteIpAddress?.ToString();
            if (allowedIps.Contains(remoteIp)) return true;
        }

        var apiKey = _configuration["Hangfire:ApiKey"];
        var requestApiKey = httpContext.Request.Headers["X-Hangfire-ApiKey"].FirstOrDefault();
        if (!string.IsNullOrEmpty(apiKey) && apiKey == requestApiKey) return true;

        return false;
    }
}
'@
Set-Content -Path "$basePath\Configuration\HangfireAuthorizationFilter.cs" -Value $hangfireAuth -Encoding UTF8
Write-Host "  ✓ Archivos: Configuration/" -ForegroundColor Green

# ============================================================
# ARCHIVO: HealthChecks/
# ============================================================
 $healthCheck = @'
using Microsoft.Extensions.Diagnostics.HealthChecks;
using TrazabilidadHangfire.Services;

namespace TrazabilidadHangfire.HealthChecks;

public class TrazabilidadHealthCheck : IHealthCheck
{
    private readonly ITrazabilidadService _trazaService;
    private readonly IJobLogService _jobLogService;

    public TrazabilidadHealthCheck(ITrazabilidadService trazaService, IJobLogService jobLogService)
    {
        _trazaService = trazaService;
        _jobLogService = jobLogService;
    }

    public async Task<HealthCheckResult> CheckHealthAsync(HealthCheckContext context, CancellationToken cancellationToken = default)
    {
        var datos = new Dictionary<string, object>();
        var problemas = new List<string>();

        var ultimaEjecucion = await _jobLogService.ObtenerUltimaEjecucionAsync("SINCRONIZACION");
        if (ultimaEjecucion == null)
        {
            datos["ultima_ejecucion"] = "Nunca";
            return HealthCheckResult.Degraded("No hay ejecuciones registradas", datos: datos);
        }

        datos["ultima_ejecucion"] = ultimaEjecucion.FechaInicio.ToString("yyyy-MM-dd HH:mm:ss");
        datos["estado_ultima"] = ultimaEjecucion.Estado;

        if (ultimaEjecucion.Estado == "ERROR") problemas.Add($"Última ejecución falló: {ultimaEjecucion.Mensaje}");

        var tiempoDesdeUltima = DateTime.Now - ultimaEjecucion.FechaInicio;
        if (tiempoDesdeUltima.TotalHours > 6) problemas.Add($"Última ejecución hace {tiempoDesdeUltima.TotalHours:F1} horas");

        try
        {
            var verificacion = await _trazaService.VerificarIntegridadDetalleAsync(DateTime.Today);
            datos["integridad_hoy"] = verificacion.EsValida;
            if (!verificacion.EsValida && verificacion.RegistrosOrigen > 0) problemas.Add($"Integridad fallida: diff {verificacion.Diferencia}");
        }
        catch (Exception ex) { datos["error_verificacion"] = ex.Message; }

        if (problemas.Any())
        {
            var msg = string.Join("; ", problemas);
            return ultimaEjecucion.Estado == "ERROR" && tiempoDesdeUltima.TotalHours > 6
                ? HealthCheckResult.Unhealthy(msg, datos: datos)
                : HealthCheckResult.Degraded(msg, datos: datos);
        }

        return HealthCheckResult.Healthy("OK", datos: datos);
    }
}
'@
Set-Content -Path "$basePath\HealthChecks\TrazabilidadHealthCheck.cs" -Value $healthCheck -Encoding UTF8
Write-Host "  ✓ Archivo: HealthChecks/" -ForegroundColor Green

# ============================================================
# ARCHIVO: Controllers/
# ============================================================
 $controller = @'
using Hangfire;
using Microsoft.AspNetCore.Mvc;
using TrazabilidadHangfire.Data;
using TrazabilidadHangfire.Jobs;
using TrazabilidadHangfire.Models;
using TrazabilidadHangfire.Services;

namespace TrazabilidadHangfire.Controllers;

[ApiController]
[Route("api/[controller]")]
public class TrazabilidadController : ControllerBase
{
    private readonly IBackgroundJobClient _backgroundJobClient;
    private readonly IRecurringJobManager _recurringJobManager;
    private readonly ITrazabilidadService _trazaService;
    private readonly IJobLogService _jobLogService;

    public TrazabilidadController(IBackgroundJobClient backgroundJobClient, IRecurringJobManager recurringJobManager, ITrazabilidadService trazaService, IJobLogService jobLogService)
    {
        _backgroundJobClient = backgroundJobClient;
        _recurringJobManager = recurringJobManager;
        _trazaService = trazaService;
        _jobLogService = jobLogService;
    }

    [HttpPost("ejecutar-ahora")]
    public IActionResult EjecutarAhora()
    {
        var jobId = _backgroundJobClient.Enqueue<TrazabilidadJob>(x => x.EjecutarActualizacionAsync(null), "trazabilidad");
        return Accepted(new { Mensaje = "Job encolado", JobId = jobId });
    }

    [HttpPost("reprocesar/{fecha:datetime}")]
    public IActionResult ReprocesarFecha(DateTime fecha, [FromBody] ReprocesarRequest request)
    {
        var jobId = _backgroundJobClient.Enqueue<TrazabilidadJob>(x => x.ReprocesarFechaAsync(fecha.Date, request.Motivo), "trazabilidad");
        return Accepted(new { Mensaje = $"Re-procesamiento para {fecha:yyyy-MM-dd} encolado", JobId = jobId });
    }

    [HttpPost("reprocesar-rango")]
    public IActionResult ReprocesarRango([FromBody] ReprocesarRangoRequest request)
    {
        var jobId = _backgroundJobClient.Enqueue<TrazabilidadJob>(x => x.ReprocesarRangoFechasAsync(request.FechaInicio.Date, request.FechaFin.Date, request.Motivo), "trazabilidad");
        return Accepted(new { Mensaje = "Rango encolado", JobId = jobId });
    }

    [HttpPost("verificar-integridad")]
    public IActionResult VerificarIntegridad([FromBody] VerificarRequest? request = null)
    {
        var jobId = _backgroundJobClient.Enqueue<VerificacionJob>(x => x.VerificarIntegridadAsync(request?.Fechas), "trazabilidad");
        return Accepted(new { Mensaje = "Verificación encolada", JobId = jobId });
    }

    [HttpGet("estadisticas")]
    public async Task<ActionResult<DashboardStats>> ObtenerEstadisticas() => Ok(await _trazaService.ObtenerEstadisticasAsync());

    [HttpGet("historial")]
    public async Task<ActionResult<List<EjecucionRegistro>>> ObtenerHistorial([FromQuery] DateTime? fechaInicio, [FromQuery] DateTime? fechaFin, [FromQuery] string? estado)
        => Ok(await _jobLogService.ObtenerEjecucionesAsync(fechaInicio, fechaFin, estado));

    [HttpGet("verificar/{fecha:datetime}")]
    public async Task<ActionResult<ResultadoVerificacion>> VerificarFecha(DateTime fecha) => Ok(await _trazaService.VerificarIntegridadDetalleAsync(fecha.Date));

    [HttpPost("pausar")]
    public IActionResult Pausar() { _recurringJobManager.RemoveIfExists("trazabilidad-sincronizacion"); return Ok(new { Mensaje = "Pausado" }); }

    [HttpPost("reanudar")]
    public IActionResult Reanudar()
    {
        _recurringJobManager.AddOrUpdate<TrazabilidadJob>("trazabilidad-sincronizacion", job => job.EjecutarActualizacionAsync(null), "0 2,6,10,14,18,22 * * *",
            new RecurringJobOptions { TimeZone = TimeZoneInfo.FindSystemTimeZoneById("Central Standard Time"), Queue = "trazabilidad" });
        return Ok(new { Mensaje = "Reanudado" });
    }
}

public class ReprocesarRequest { public string Motivo { get; set; } = "Manual"; }
public class ReprocesarRangoRequest { public DateTime FechaInicio { get; set; } public DateTime FechaFin { get; set; } public string Motivo { get; set; } = "Manual"; }
public class VerificarRequest { public List<DateTime>? Fechas { get; set; } }
'@
Set-Content -Path "$basePath\Controllers\TrazabilidadController.cs" -Value $controller -Encoding UTF8
Write-Host "  ✓ Archivo: Controllers/" -ForegroundColor Green

# ============================================================
# ARCHIVO: DatabaseInit.sql
# ============================================================
 $sqlInit = @'
-- ============================================
-- BASE DE DATOS PARA TRAZABILIDAD
-- ============================================
USE master;
GO

IF NOT EXISTS (SELECT * FROM sys.databases WHERE name = 'trazabilidad_app')
BEGIN
    CREATE DATABASE trazabilidad_app;
END
GO

USE trazabilidad_app;
GO

IF NOT EXISTS (SELECT * FROM sys.tables WHERE name = 'ejecucion_registros')
BEGIN
    CREATE TABLE ejecucion_registros (
        id NVARCHAR(20) NOT NULL PRIMARY KEY,
        fecha_proceso DATE NOT NULL,
        tipo_ejecucion NVARCHAR(50) NOT NULL DEFAULT 'SINCRONIZACION',
        estado NVARCHAR(30) NOT NULL DEFAULT 'EN_PROGRESO',
        fecha_inicio DATETIME NOT NULL DEFAULT GETDATE(),
        fecha_fin DATETIME NULL,
        duracion_ms FLOAT NULL,
        registros_leidos INT NOT NULL DEFAULT 0,
        registros_procesados INT NOT NULL DEFAULT 0,
        integridad_ok BIT NULL,
        mensaje NVARCHAR(1000) NULL,
        stack_trace NVARCHAR(MAX) NULL
    );

    CREATE INDEX ix_ejecucion_fecha_proceso ON ejecucion_registros(fecha_proceso);
    CREATE INDEX ix_ejecucion_tipo ON ejecucion_registros(tipo_ejecucion);
    CREATE INDEX ix_ejecucion_estado ON ejecucion_registros(estado);
    CREATE INDEX ix_ejecucion_fecha_inicio ON ejecucion_registros(fecha_inicio);
END
GO

IF NOT EXISTS (SELECT * FROM sys.databases WHERE name = 'trazabilidad_hangfire')
BEGIN
    CREATE DATABASE trazabilidad_hangfire;
END
GO

PRINT 'Inicialización completada';
GO
'@
Set-Content -Path "$basePath\DatabaseInit.sql" -Value $sqlInit -Encoding UTF8
Write-Host "  ✓ Archivo: DatabaseInit.sql" -ForegroundColor Green

# ============================================================
# FINALIZAR
# ============================================================
Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "  ¡PROYECTO CREADO EXITOSAMENTE!" -ForegroundColor Green
Write-Host "================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "  Ubicación: $basePath" -ForegroundColor Yellow
Write-Host ""
Write-Host "  PRÓXIMOS PASOS:" -ForegroundColor White
Write-Host "  1. Editar appsettings.json con tus conexiones" -ForegroundColor White
Write-Host "  2. Ejecutar DatabaseInit.sql en SQL Server" -ForegroundColor White
Write-Host "  3. cd $basePath" -ForegroundColor White
Write-Host "  4. dotnet restore" -ForegroundColor White
Write-Host "  5. dotnet ef migrations add InitialCreate" -ForegroundColor White
Write-Host "  6. dotnet ef database update" -ForegroundColor White
Write-Host "  7. dotnet run" -ForegroundColor White
Write-Host ""
Write-Host "  Dashboard: http://localhost:5000/hangfire" -ForegroundColor Cyan
Write-Host "================================================" -ForegroundColor Cyan

# Abrir carpeta
Invoke-Item $basePath
