class PwaController < ApplicationController
  def manifest
    respond_to do |format|
      format.json do
        manifest_json = {
          name: "Beauty Marketplace - Book Beauty Services",
          short_name: "Beauty Marketplace",
          description: "Connect with professional hairstylists and beauty experts. Book seamlessly via WhatsApp.",
          start_url: "/",
          display: "standalone",
          background_color: "#ffffff",
          theme_color: "#d946ef", # Purple theme color
          icons: [
            {
              src: "/pwa-icons/icon-72x72.png",
              sizes: "72x72",
              type: "image/png",
              purpose: "maskable any"
            },
            {
              src: "/pwa-icons/icon-96x96.png", 
              sizes: "96x96",
              type: "image/png",
              purpose: "maskable any"
            },
            {
              src: "/pwa-icons/icon-128x128.png",
              sizes: "128x128", 
              type: "image/png",
              purpose: "maskable any"
            },
            {
              src: "/pwa-icons/icon-144x144.png",
              sizes: "144x144",
              type: "image/png",
              purpose: "maskable any"
            },
            {
              src: "/pwa-icons/icon-152x152.png",
              sizes: "152x152",
              type: "image/png",
              purpose: "maskable any"
            },
            {
              src: "/pwa-icons/icon-192x192.png",
              sizes: "192x192",
              type: "image/png",
              purpose: "maskable any"
            },
            {
              src: "/pwa-icons/icon-384x384.png",
              sizes: "384x384",
              type: "image/png",
              purpose: "maskable any"
            },
            {
              src: "/pwa-icons/icon-512x512.png",
              sizes: "512x512",
              type: "image/png",
              purpose: "maskable any"
            }
          ],
          categories: ["business", "lifestyle", "shopping"],
          lang: "en-US",
          orientation: "portrait-primary",
          scope: "/",
          prefer_related_applications: false,
          screenshots: [
            {
              src: "/pwa-screenshots/desktop-home.png",
              sizes: "1280x720",
              type: "image/png",
              form_factor: "wide",
              label: "Beauty Marketplace Home Page"
            },
            {
              src: "/pwa-screenshots/mobile-home.png", 
              sizes: "390x844",
              type: "image/png",
              form_factor: "narrow",
              label: "Beauty Marketplace Mobile"
            }
          ],
          shortcuts: [
            {
              name: "Find Services",
              short_name: "Search",
              description: "Find beauty services near you",
              url: "/service_providers",
              icons: [
                {
                  src: "/pwa-icons/shortcut-search.png",
                  sizes: "96x96"
                }
              ]
            },
            {
              name: "Book Now",
              short_name: "Book",
              description: "Quick booking via WhatsApp",
              url: "/service_providers?quick_book=true",
              icons: [
                {
                  src: "/pwa-icons/shortcut-book.png", 
                  sizes: "96x96"
                }
              ]
            }
          ],
          related_applications: [],
          edge_side_panel: {
            preferred_width: 400
          }
        }
        
        render json: manifest_json
      end
    end
  end
  
  def service_worker
    respond_to do |format|
      format.js do
        sw_content = generate_service_worker_content
        response.headers['Content-Type'] = 'application/javascript'
        response.headers['Service-Worker-Allowed'] = '/'
        render plain: sw_content
      end
    end
  end
  
  private
  
  def generate_service_worker_content
    <<~JAVASCRIPT
      // Beauty Marketplace Service Worker
      const CACHE_NAME = 'beauty-marketplace-v1.0.0';
      const OFFLINE_URL = '/offline.html';
      
      // Files to cache for offline functionality
      const STATIC_CACHE_URLS = [
        '/',
        '/service_providers',
        '/offline.html',
        '/pwa-icons/icon-192x192.png',
        '/pwa-icons/icon-512x512.png'
      ];
      
      // Dynamic cache patterns
      const CACHE_PATTERNS = {
        images: /\\.(?:png|jpg|jpeg|gif|webp|svg)$/i,
        fonts: /\\.(?:woff|woff2|ttf|otf)$/i,
        styles: /\\.css$/i,
        scripts: /\\.js$/i,
        api: /^\\/api\\//
      };
      
      // Cache strategies
      const STRATEGIES = {
        CACHE_FIRST: 'cache-first',
        NETWORK_FIRST: 'network-first', 
        STALE_WHILE_REVALIDATE: 'stale-while-revalidate',
        NETWORK_ONLY: 'network-only'
      };
      
      // Install event - cache static resources
      self.addEventListener('install', event => {
        console.log('[SW] Installing service worker...');
        
        event.waitUntil(
          caches.open(CACHE_NAME)
            .then(cache => {
              console.log('[SW] Caching static resources');
              return cache.addAll(STATIC_CACHE_URLS);
            })
            .then(() => {
              console.log('[SW] Static resources cached successfully');
              return self.skipWaiting();
            })
            .catch(error => {
              console.error('[SW] Failed to cache static resources:', error);
            })
        );
      });
      
      // Activate event - clean up old caches
      self.addEventListener('activate', event => {
        console.log('[SW] Activating service worker...');
        
        event.waitUntil(
          caches.keys()
            .then(cacheNames => {
              return Promise.all(
                cacheNames
                  .filter(cacheName => cacheName !== CACHE_NAME)
                  .map(cacheName => {
                    console.log('[SW] Deleting old cache:', cacheName);
                    return caches.delete(cacheName);
                  })
              );
            })
            .then(() => {
              console.log('[SW] Service worker activated');
              return self.clients.claim();
            })
        );
      });
      
      // Fetch event - handle requests with caching strategies
      self.addEventListener('fetch', event => {
        const request = event.request;
        const url = new URL(request.url);
        
        // Skip non-GET requests and chrome-extension requests
        if (request.method !== 'GET' || url.protocol === 'chrome-extension:') {
          return;
        }
        
        // Handle different types of requests
        if (CACHE_PATTERNS.images.test(url.pathname)) {
          event.respondWith(handleImageRequest(request));
        } else if (CACHE_PATTERNS.fonts.test(url.pathname)) {
          event.respondWith(handleFontRequest(request));
        } else if (CACHE_PATTERNS.styles.test(url.pathname) || CACHE_PATTERNS.scripts.test(url.pathname)) {
          event.respondWith(handleStaticAssetRequest(request));
        } else if (CACHE_PATTERNS.api.test(url.pathname)) {
          event.respondWith(handleApiRequest(request));
        } else if (request.mode === 'navigate') {
          event.respondWith(handleNavigationRequest(request));
        }
      });
      
      // Handle image requests - Cache first strategy
      async function handleImageRequest(request) {
        return handleWithStrategy(request, STRATEGIES.CACHE_FIRST);
      }
      
      // Handle font requests - Cache first strategy
      async function handleFontRequest(request) {
        return handleWithStrategy(request, STRATEGIES.CACHE_FIRST);
      }
      
      // Handle static assets - Stale while revalidate
      async function handleStaticAssetRequest(request) {
        return handleWithStrategy(request, STRATEGIES.STALE_WHILE_REVALIDATE);
      }
      
      // Handle API requests - Network first with cache fallback
      async function handleApiRequest(request) {
        return handleWithStrategy(request, STRATEGIES.NETWORK_FIRST);
      }
      
      // Handle navigation requests - Network first with offline fallback
      async function handleNavigationRequest(request) {
        try {
          // Try network first
          const networkResponse = await fetch(request);
          
          // Cache successful responses
          if (networkResponse && networkResponse.status === 200) {
            const cache = await caches.open(CACHE_NAME);
            cache.put(request, networkResponse.clone());
          }
          
          return networkResponse;
        } catch (error) {
          console.log('[SW] Network failed, trying cache:', request.url);
          
          // Try to get from cache
          const cachedResponse = await caches.match(request);
          if (cachedResponse) {
            return cachedResponse;
          }
          
          // Return offline page for navigation requests
          const offlineResponse = await caches.match(OFFLINE_URL);
          if (offlineResponse) {
            return offlineResponse;
          }
          
          // Final fallback
          return new Response('Offline - Please check your internet connection', {
            status: 503,
            statusText: 'Service Unavailable'
          });
        }
      }
      
      // Generic strategy handler
      async function handleWithStrategy(request, strategy) {
        const cache = await caches.open(CACHE_NAME);
        
        switch (strategy) {
          case STRATEGIES.CACHE_FIRST:
            return cacheFirst(request, cache);
          
          case STRATEGIES.NETWORK_FIRST:
            return networkFirst(request, cache);
            
          case STRATEGIES.STALE_WHILE_REVALIDATE:
            return staleWhileRevalidate(request, cache);
            
          default:
            return fetch(request);
        }
      }
      
      // Cache first strategy
      async function cacheFirst(request, cache) {
        const cachedResponse = await cache.match(request);
        
        if (cachedResponse) {
          return cachedResponse;
        }
        
        try {
          const networkResponse = await fetch(request);
          if (networkResponse && networkResponse.status === 200) {
            cache.put(request, networkResponse.clone());
          }
          return networkResponse;
        } catch (error) {
          console.log('[SW] Cache first failed:', error);
          throw error;
        }
      }
      
      // Network first strategy
      async function networkFirst(request, cache) {
        try {
          const networkResponse = await fetch(request);
          if (networkResponse && networkResponse.status === 200) {
            cache.put(request, networkResponse.clone());
          }
          return networkResponse;
        } catch (error) {
          console.log('[SW] Network first failed, trying cache:', error);
          const cachedResponse = await cache.match(request);
          if (cachedResponse) {
            return cachedResponse;
          }
          throw error;
        }
      }
      
      // Stale while revalidate strategy
      async function staleWhileRevalidate(request, cache) {
        const cachedResponse = await cache.match(request);
        
        const fetchPromise = fetch(request).then(networkResponse => {
          if (networkResponse && networkResponse.status === 200) {
            cache.put(request, networkResponse.clone());
          }
          return networkResponse;
        }).catch(error => {
          console.log('[SW] Stale while revalidate fetch failed:', error);
        });
        
        return cachedResponse || fetchPromise;
      }
      
      // Background sync for offline actions
      self.addEventListener('sync', event => {
        console.log('[SW] Background sync triggered:', event.tag);
        
        if (event.tag === 'booking-sync') {
          event.waitUntil(syncBookings());
        } else if (event.tag === 'review-sync') {
          event.waitUntil(syncReviews());
        }
      });
      
      // Sync offline bookings
      async function syncBookings() {
        try {
          console.log('[SW] Syncing offline bookings...');
          // Implementation would sync stored offline booking data
          // This is a placeholder for the actual sync logic
        } catch (error) {
          console.error('[SW] Booking sync failed:', error);
        }
      }
      
      // Sync offline reviews
      async function syncReviews() {
        try {
          console.log('[SW] Syncing offline reviews...');
          // Implementation would sync stored offline review data
          // This is a placeholder for the actual sync logic
        } catch (error) {
          console.error('[SW] Review sync failed:', error);
        }
      }
      
      // Push notification handling
      self.addEventListener('push', event => {
        console.log('[SW] Push notification received');
        
        if (!event.data) {
          console.log('[SW] Push notification has no data');
          return;
        }
        
        try {
          const data = event.data.json();
          console.log('[SW] Push data:', data);
          
          const options = {
            body: data.body || 'You have a new notification',
            icon: '/pwa-icons/icon-192x192.png',
            badge: '/pwa-icons/badge-96x96.png',
            image: data.image,
            data: data.data || {},
            actions: data.actions || [],
            tag: data.tag || 'default',
            requireInteraction: data.requireInteraction || false,
            silent: data.silent || false,
            vibrate: data.vibrate || [200, 100, 200]
          };
          
          event.waitUntil(
            self.registration.showNotification(data.title || 'Beauty Marketplace', options)
          );
        } catch (error) {
          console.error('[SW] Push notification error:', error);
        }
      });
      
      // Notification click handling
      self.addEventListener('notificationclick', event => {
        console.log('[SW] Notification clicked:', event.notification);
        
        event.notification.close();
        
        const notificationData = event.notification.data || {};
        const url = notificationData.url || '/';
        
        event.waitUntil(
          clients.matchAll({ type: 'window' }).then(clientList => {
            // Check if app is already open
            for (let client of clientList) {
              if (client.url.includes(url) && 'focus' in client) {
                return client.focus();
              }
            }
            
            // Open new window/tab if app not open
            if (clients.openWindow) {
              return clients.openWindow(url);
            }
          })
        );
      });
      
      // Message handling from main thread
      self.addEventListener('message', event => {
        console.log('[SW] Message received:', event.data);
        
        if (event.data && event.data.type === 'SKIP_WAITING') {
          self.skipWaiting();
        }
      });
      
      console.log('[SW] Service Worker loaded successfully');
    JAVASCRIPT
  end
end