// Compare logical structure across servers. UUIDs change on restore.
for (const name of ["omada", "omada_data"]) {
  const database = db.getSiblingDB(name);
  for (const key of database.getCollectionNames().sort()) {
    const collection = database.getCollection(key);
    const indexes = collection.getIndexes().sort((a, b) => a.name.localeCompare(b.name));
    print(EJSON.stringify([name, key, collection.countDocuments({}), indexes]));
  }
}
