# Application routes

Only the singleton object observed at boot gets the RouteSet return. The same application class can construct an instance with a different @routes. Rails::Engine and the application class retain their existing signatures.
