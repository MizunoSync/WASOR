CREATE TABLE IF NOT EXISTS protected_authors (
 user_id INTEGER PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE
);
CREATE VIEW IF NOT EXISTS message_delete_permissions AS
 SELECT actor.user_id AS actor, m.id AS message_id, m.room
 FROM messages m JOIN users author ON author.user_id=m.user_id
 JOIN users actor ON actor.consent=1 AND actor.role IN ('admin','moderator')
 LEFT JOIN protected_authors protected ON protected.user_id=m.user_id
 WHERE m.deleted=0 AND m.room NOT LIKE 'legacy:%'
 AND (actor.user_id=m.user_id OR
      (protected.user_id IS NULL AND author.role<>'admin'
       AND (actor.role='admin' OR author.role='member')));
