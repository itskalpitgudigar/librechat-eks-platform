// Runs ONCE, on MongoDB's very first start with an empty disk (the official
// image runs every file in /docker-entrypoint-initdb.d after creating the
// root user). Creates the user LibreChat logs in with: it may read and write
// the LibreChat database and nothing else, so a bug or leak in the app can't
// touch other databases or manage users.
//
// The password comes from the MONGO_APP_PASSWORD environment variable (from
// the mongodb Kubernetes Secret, which External Secrets fills in).
db.getSiblingDB("LibreChat").createUser({
  user: "librechat",
  pwd: process.env.MONGO_APP_PASSWORD,
  roles: [{ role: "readWrite", db: "LibreChat" }],
});
