# La compilazione gira sulla piattaforma di chi compila e produce l'API per quella di destinazione (amd64 o arm64):
# niente emulazione nelle build multi-architettura.
FROM --platform=$BUILDPLATFORM mcr.microsoft.com/dotnet/sdk:11.0 AS build
ARG TARGETARCH
# Versione e commit mostrati nella pagina Stato del sistema (la pipeline li passa con --build-arg).
ARG APP_VERSION=0.0.0-locale
ARG SOURCE_REVISION=
WORKDIR /src
COPY . .
RUN dotnet publish src/TravelPlanner.Api/TravelPlanner.Api.csproj -c Release -a $TARGETARCH -o /app/publish     -p:InformationalVersion=$APP_VERSION -p:SourceRevisionId=$SOURCE_REVISION

FROM mcr.microsoft.com/dotnet/aspnet:11.0
WORKDIR /app
COPY --from=build /app/publish .
# Cartella degli allegati (volume in produzione), di proprietà dell'utente senza privilegi dell'immagine.
RUN mkdir -p /data/attachments && chown -R $APP_UID /data
USER $APP_UID
ENV ASPNETCORE_URLS=http://+:8080 \
    ASPNETCORE_ENVIRONMENT=Production
EXPOSE 8080
ENTRYPOINT ["dotnet", "TravelPlanner.Api.dll"]
