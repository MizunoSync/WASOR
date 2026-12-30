-- Public grouping is independent of authentication, roles and private access.
CREATE TABLE IF NOT EXISTS public_profiles (
 roblox_id INTEGER PRIMARY KEY CHECK(roblox_id>0),
 username TEXT NOT NULL COLLATE NOCASE
);
CREATE TABLE IF NOT EXISTS profile_sessions (
 user_id INTEGER PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE,
 roblox_id INTEGER NOT NULL REFERENCES public_profiles(roblox_id)
);
CREATE INDEX IF NOT EXISTS sessions_by_profile ON profile_sessions(roblox_id);
INSERT OR IGNORE INTO public_profiles SELECT user_id,username FROM users WHERE user_id>0 AND consent=1;
INSERT OR IGNORE INTO profile_sessions SELECT user_id,user_id FROM users WHERE user_id>0 AND consent=1;
CREATE VIEW IF NOT EXISTS public_members AS
 SELECT u.user_id,COALESCE(a.roblox_id,u.user_id) profile_id,COALESCE(a.username,p.name,u.username) username,u.role,u.last_seen
 FROM users u LEFT JOIN visible_names p USING(user_id)
 LEFT JOIN profile_sessions s ON s.user_id=u.user_id AND (u.user_id>0 OR p.name IS NOT NULL)
 LEFT JOIN public_profiles a ON a.roblox_id=s.roblox_id
 WHERE u.consent=1;
CREATE VIEW IF NOT EXISTS profile_directory AS
 SELECT user_id,profile_id,username,role,last_seen FROM
 (SELECT *,ROW_NUMBER() OVER(PARTITION BY profile_id ORDER BY last_seen DESC,user_id) n FROM public_members)
 WHERE n=1;
