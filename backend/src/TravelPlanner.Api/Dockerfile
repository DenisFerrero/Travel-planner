# La compilazione gira sulla piattaforma di chi compila e produce l'API per quella di destinazione (amd64 o arm64):
# niente emulazione nelle build multi-architettura.
FROM --platform=$BUILDPLATFORM mcr.microsoft.com/dotnet/sdk:10.0 AS build
ARG TARGETARCH
WORKDIR /src
COPY . .
RUN dotnet publish src/TravelPlanner.Api/TravelPlanner.Api.csproj -c Release -a $TARGETARCH -o /app/publish

FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /app/publish .
# Cartella degli allegati (volume in produzione), di proprietà dell'utente senza privilegi dell'immagine.
RUN mkdir -p /data/attachments && chown -R $APP_UID /data
USER $APP_UID
ENV ASPNETCORE_URLS=http://+:8080 \
    ASPNETCORE_ENVIRONMENT=Production
EXPOSE 8080
ENTRYPOINT ["dotnet", "TravelPlanner.Api.dll"]
