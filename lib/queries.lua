local queries = {}

local registry = {
  {
    name = "kerberoastable-path",
    category = "attackpath",
    description = "shortest paths from Kerberoastable users to Domain Admins",
    cypher = [[MATCH (u:User {hasspn: true}), (g:Group)
WHERE u.domain = '{{DOMAIN}}' AND g.objectid ENDS WITH '-512'
MATCH p = shortestPath((u)-[*1..]->(g))
WITH u, g, p
RETURN u.name AS source, g.name AS target, length(p) AS hops
ORDER BY hops]],
  },
  {
    name = "asrep-path",
    category = "attackpath",
    description = "shortest paths from AS-REP roastable users to Domain Admins",
    cypher = [[MATCH (u:User)
WHERE u.dontreqpreauth = true AND u.enabled = true AND u.domain = '{{DOMAIN}}'
MATCH (g:Group)
WHERE g.objectid ENDS WITH '-512'
MATCH p = shortestPath((u)-[*1..]->(g))
WITH u, g, p
RETURN u.name AS source, g.name AS target, length(p) AS hops
ORDER BY hops]],
  },
  {
    name = "localadmin-reachability",
    category = "attackpath",
    description = "hosts reachable as local admin for a given user",
    cypher = [[MATCH (u:User {name: '{{USER}}'})
MATCH (u)-[:AdminTo|GenericAll*1..]->(c:Computer)
WHERE c.domain = '{{DOMAIN}}'
WITH DISTINCT c
RETURN c.name AS host
ORDER BY host]],
  },
  {
    name = "unconstrained-delegation",
    category = "delegation",
    description = "hosts with unconstrained delegation enabled",
    cypher = [[MATCH (c:Computer)
WHERE c.unconstraineddelegation = true AND c.domain = '{{DOMAIN}}'
WITH c
RETURN c.name AS host, c.enabled AS enabled
ORDER BY host]],
  },
  {
    name = "trusted-delegation",
    category = "delegation",
    description = "accounts with constrained delegation targets",
    cypher = [[MATCH (n)-[:AllowedToDelegate]->(t)
WHERE n.domain = '{{DOMAIN}}'
WITH n, collect(DISTINCT t.name) AS targets
RETURN n.name AS delegator, targets
ORDER BY delegator]],
  },
  {
    name = "genericall-to-da",
    category = "acl",
    description = "nodes holding GenericAll over the Domain Admins group or its members",
    cypher = [[MATCH (g:Group)
WHERE g.objectid ENDS WITH '-512'
MATCH (n)-[r:GenericAll]->(g)
WHERE n.domain = '{{DOMAIN}}'
WITH n, g
RETURN labels(n)[0] AS kind, n.name AS holder, g.name AS target
UNION
MATCH (g:Group)
WHERE g.objectid ENDS WITH '-512'
MATCH (m)-[:MemberOf*1..]->(g)
MATCH (n)-[:GenericAll]->(m)
WHERE n.domain = '{{DOMAIN}}'
WITH n, m
RETURN labels(n)[0] AS kind, n.name AS holder, m.name AS target]],
  },
  {
    name = "dcsync-rights",
    category = "acl",
    description = "holders of GetChanges, GetChangesAll or AllExtendedRights on the domain",
    cypher = [[MATCH (n)-[r:GetChanges|GetChangesAll|AllExtendedRights]->(d:Domain)
WHERE d.name = '{{DOMAIN}}'
WITH DISTINCT n, type(r) AS right
RETURN n.name AS holder, right
ORDER BY holder]],
  },
  {
    name = "gpo-abuse",
    category = "acl",
    description = "GPOs with write style ACLs linked to OUs that contain users",
    cypher = [[MATCH (ou:OU)
WHERE ou.domain = '{{DOMAIN}}'
MATCH (ou)-[:GPLink]->(gpo:GPO)
MATCH (n)-[r:WriteDacl|GenericAll|GenericWrite|WriteOwner]->(gpo)
WHERE n.domain = '{{DOMAIN}}'
MATCH (ou)-[:Contains]->(u:User)
WITH DISTINCT ou, gpo, n, type(r) AS right, count(u) AS users
RETURN ou.name AS ou, gpo.name AS gpo, n.name AS holder, right, users
ORDER BY ou]],
  },
  {
    name = "nopreauth-computers",
    category = "hygiene",
    description = "computers that do not require Kerberos pre-authentication",
    cypher = [[MATCH (c:Computer)
WHERE c.dontreqpreauth = true AND c.domain = '{{DOMAIN}}'
WITH c
RETURN c.name AS host, c.operatingsystem AS os
ORDER BY host]],
  },
  {
    name = "passnotreq-users",
    category = "hygiene",
    description = "enabled accounts where the password is not required",
    cypher = [[MATCH (u:User)
WHERE u.passwordnotreqd = true AND u.enabled = true AND u.domain = '{{DOMAIN}}'
WITH u
RETURN u.name AS user, u.pwdlastset AS pwdlastset
ORDER BY user]],
  },
  {
    name = "password-last-set",
    category = "hygiene",
    description = "staleness report of password last set timestamps, oldest first",
    cypher = [[MATCH (u:User)
WHERE u.enabled = true AND u.pwdlastset > 0 AND u.domain = '{{DOMAIN}}'
WITH u
RETURN u.name AS user, u.pwdlastset AS pwdlastset, u.admincount AS admincount
ORDER BY pwdlastset]],
  },
  {
    name = "spn-accounts",
    category = "inventory",
    description = "inventory of accounts holding service principal names",
    cypher = [[MATCH (u:User {hasspn: true})
WHERE u.domain = '{{DOMAIN}}'
WITH u
RETURN u.name AS user, u.serviceprincipalnames AS spns
ORDER BY user]],
  },
  {
    name = "sqladmin-mapping",
    category = "inventory",
    description = "users with SQL admin rights mapped to hosts",
    cypher = [[MATCH (u:User)-[:SQLAdmin]->(c:Computer)
WHERE u.domain = '{{DOMAIN}}'
WITH u, collect(DISTINCT c.name) AS hosts
RETURN u.name AS user, hosts
ORDER BY user]],
  },
  {
    name = "da-sessions",
    category = "inventory",
    description = "hosts where Domain Admin members hold sessions",
    cypher = [[MATCH (g:Group)
WHERE g.objectid ENDS WITH '-512'
MATCH (u:User)-[:MemberOf*1..]->(g)
MATCH (c:Computer)-[:HasSession]->(u)
WHERE c.domain = '{{DOMAIN}}'
WITH DISTINCT c, u
RETURN c.name AS host, u.name AS user
ORDER BY host]],
  },
}

function queries.list(category)
  local out = {}
  for i, entry in ipairs(registry) do
    if category == nil or entry.category == category then
      out[#out + 1] = entry
    end
  end
  return out
end

function queries.get(name)
  for i, entry in ipairs(registry) do
    if entry.name == name then
      return entry
    end
  end
  return nil
end

function queries.names()
  local out = {}
  for i, entry in ipairs(registry) do
    out[#out + 1] = entry.name
  end
  return out
end

function queries.categories()
  local seen = {}
  local out = {}
  for i, entry in ipairs(registry) do
    if not seen[entry.category] then
      seen[entry.category] = true
      out[#out + 1] = entry.category
    end
  end
  table.sort(out)
  return out
end

function queries.count()
  return #registry
end

queries.version = "0.1.0"

return queries
