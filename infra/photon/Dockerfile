# Photon (https://github.com/komoot/photon): ricerca dei luoghi su OpenStreetMap, self-hosted.
# Il database sta nel volume /photon (infra/data/photon): lo prepara infra/scripts/build-geocoding.sh dai dump
# per paese di download1.graphhopper.com. Cambiando versione di Photon va reimportato.
FROM eclipse-temurin:21-jre

ARG PHOTON_VERSION=1.3.0
RUN apt-get update && apt-get install -y --no-install-recommends zstd curl && rm -rf /var/lib/apt/lists/* \
 && mkdir -p /opt/photon \
 && curl -fsSL -o /opt/photon/photon.jar "https://github.com/komoot/photon/releases/download/${PHOTON_VERSION}/photon-${PHOTON_VERSION}.jar"

COPY photon/entrypoint.sh /usr/local/bin/photon-entrypoint
RUN chmod +x /usr/local/bin/photon-entrypoint

# Memoria: di base Java prende il 65% del limite del container (PHOTON_MEMORY nel compose di produzione);
# PHOTON_HEAP (es. 2g) fissa l'heap a mano.
ENV PHOTON_HEAP= \
    PHOTON_LANGUAGES=it,en,es \
    PHOTON_EXTRA_TAGS=opening_hours,website,contact:website,url,phone,contact:phone
VOLUME /photon
EXPOSE 2322
ENTRYPOINT ["photon-entrypoint"]
CMD ["serve"]
