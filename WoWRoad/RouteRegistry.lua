local _, addon = ...
addon.routes = {}

function WoWRoadRegisterRoute(route)
    if type(route) == "table" and route.schema == "wowpex.route/1"
        and type(route.routeId) == "string" and type(route.name) == "string" then
        addon.routes[route.routeId] = route
    end
end
