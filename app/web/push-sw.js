// Notifiche push dell'app web (lib/features/notifications/device/push_web.dart): il server manda il testo già scritto
// nella lingua scelta, cifrato per questo browser; il browser lo decifra e il service worker lo mostra. Un clic porta
// l'app alla pagina della notifica: la scheda aperta se c'è, altrimenti una nuova.

self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", event => event.waitUntil(self.clients.claim()));

self.addEventListener("push", event => {
	let message;
	try {
		message = event.data.json();
	} catch {
		return;
	}
	event.waitUntil((async () => {
		// App aperta e in primo piano: la notifica la mostra già lei, nell'elenco.
		const windows = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
		if (windows.some(client => client.focused && client.visibilityState === "visible")) return;
		await self.registration.showNotification(message.title, {
			body: message.body,
			// Una notifica che si somma alla precedente ("ha fatto 3 modifiche") la sostituisce.
			tag: String(message.id),
			renotify: true,
			icon: "icons/Icon-192.png",
			badge: "icons/Icon-192.png",
			data: { route: message.route }
		});
	})());
});

self.addEventListener("notificationclick", event => {
	event.notification.close();
	const route = event.notification.data?.route ?? "/notifications";
	event.waitUntil((async () => {
		const windows = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
		const app = windows.find(client => new URL(client.url).origin === self.location.origin);
		if (app) {
			app.postMessage({ type: "push-open", route });
			await app.focus();
			return;
		}
		await self.clients.openWindow(new URL(`./#${route}`, self.location).href);
	})());
});
