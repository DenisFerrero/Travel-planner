# La compilazione gira sulla piattaforma di chi compila e produce l'API per quella di destinazione (amd64 o arm64):
# niente emulazione per compilare; solo il RUN dello stadio finale (cartelle dei dati) gira in QEMU per arm64.
FROM --platform=$BUILDPLATFORM mcr.microsoft.com/dotnet/sdk:10.0 AS build
ARG TARGETARCH
# Versione e commit mostrati da /api/version e dalla pagina Stato del sistema (la pipeline li passa con --build-arg).
ARG APP_VERSION=0.0.0-locale
ARG SOURCE_REVISION=
WORKDIR /src
COPY . .
RUN dotnet publish src/TravelPlanner.Api/TravelPlanner.Api.csproj -c Release -a $TARGETARCH -o /app/publish -p:Version=$APP_VERSION -p:SourceRevisionId=$SOURCE_REVISION

FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /app/publish .
# Cartelle degli allegati e dei file in arrivo (volumi in produzione), dell'utente senza privilegi dell'immagine: un
# volume nuovo prende proprietario e permessi da qui.
RUN mkdir -p /data/attachments /data/uploads && chown -R $APP_UID /data && chmod 700 /data/uploads
USER $APP_UID
ENV ASPNETCORE_URLS=http://+:8080 \
    ASPNETCORE_ENVIRONMENT=Production
EXPOSE 8080
ENTRYPOINT ["dotnet", "TravelPlanner.Api.dll"]
