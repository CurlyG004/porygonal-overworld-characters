local CharacterRuntime = {}

-- OWC-T049: temporary artistic validation. Set false and reload the mod to
-- restore originals; remove this routing after the final asset integration.
local USE_OUTLINE_UV_BATCH = false

function CharacterRuntime.create(
    mod,
    loadLocalModule,
    versionGroup
)

assert(
    versionGroup ~= nil,
    "character_runtime.lua expected versionGroup"
)

    local function meshAssetPath(path)
        if USE_OUTLINE_UV_BATCH and type(mod.info) == "function" then
            local variant = "variants/outline_uv_batch/" .. path
            if mod:info(variant) then return variant end
        end
        return path
    end

    ----------------------------------------------------------------
    -- Gen1Recomp modules
    --
    -- These describe the CHARACTER DATA semantics used by Porygonal.
    -- They are intentionally kept out of renderer-specific adapters.
    ----------------------------------------------------------------

    local SR =
        require(
            "src.render.SpriteRenderer"
        )


    local TileRenderer =
        require(
            "src.render.TileRenderer"
        )


    local PaletteFX =
        require(
            "src.render.PaletteFX"
        )

    ----------------------------------------------------------------
    -- Version-aware palette resolver
    ----------------------------------------------------------------

    local PaletteResolverModule =
        loadLocalModule(
            "palettes/palette_resolver.lua"
        )

    assert(
        PaletteResolverModule
            and type(PaletteResolverModule.create)
                == "function",
        "Could not load Porygonal palette resolver"
    )


    local PaletteResolver =
        PaletteResolverModule.create(
            loadLocalModule
        )
        

    ----------------------------------------------------------------
    -- Protected character package V4
    --
    -- The package is a storage layer only. Registry and renderer adapters
    -- continue to request the same logical .lua paths as before.
    --
    -- V4 does NOT contain Lua source. Each protected chunk decodes directly
    -- to the mesh table expected by the existing renderer pipeline.
    ----------------------------------------------------------------

    local PACKAGE_PATH =
        "assets/porygonal_characters.pak"

    local PACKAGE_MAGIC =
        "PGCHAR04"

    local PACKAGE_VERSION =
        4

    local PACKAGE_MASTER_SEED =
        0x51A7C3D9

    local FIXED_SCALE =
        1000000

    local bitlib =
        bit

    if not bitlib then

        local okBit,
              loadedBit =
            pcall(
                require,
                "bit"
            )

        if okBit then
            bitlib = loadedBit
        end

    end

    assert(
        bitlib
            and bitlib.band
            and bitlib.bxor
            and bitlib.lshift
            and bitlib.rshift,
        "Porygonal protected assets require LuaJIT bit operations"
    )

    local band =
        bitlib.band

    local bxor =
        bitlib.bxor

    local lshift =
        bitlib.lshift

    local rshift =
        bitlib.rshift

    local packageState = {
        loaded = false,
        failed = false,
        bytes = nil,
        index = nil
    }


    local function u32(value)

        if value < 0 then
            return value + 4294967296
        end

        return value
    end


    local function readU16LE(
        bytes,
        offset
    )

        local a,
              b =
            bytes:byte(
                offset,
                offset + 1
            )

        if not b then
            return nil
        end

        return a
            + b * 256
    end


    local function readU32LE(
        bytes,
        offset
    )

        local a,
              b,
              c,
              d =
            bytes:byte(
                offset,
                offset + 3
            )

        if not d then
            return nil
        end

        return a
            + b * 256
            + c * 65536
            + d * 16777216
    end


    local function readS32LE(
        bytes,
        offset
    )

        local value =
            readU32LE(
                bytes,
                offset
            )

        if not value then
            return nil
        end

        if value >= 2147483648 then
            value =
                value - 4294967296
        end

        return value
    end


    local function assetHash(path)

        local normalized =
            tostring(path)
                :gsub("\\", "/")
                :lower()

        local h =
            5381

        for i = 1, #normalized do

            h =
                band(
                    h
                        + lshift(h, 5)
                        + normalized:byte(i),
                    0xffffffff
                )

        end

        return u32(h)
    end


    local function streamSeed(
        nameHash,
        rawSize
    )

        local seed =
            bxor(
                PACKAGE_MASTER_SEED,
                nameHash,
                lshift(rawSize, 7),
                rshift(rawSize, 3)
            )

        seed =
            band(
                seed,
                0xffffffff
            )

        if seed == 0 then
            seed = 0x6d2b79f5
        end

        return seed
    end


    local function nextStreamByte(state)

        state =
            bxor(
                state,
                lshift(state, 13)
            )

        state =
            bxor(
                state,
                rshift(state, 17)
            )

        state =
            bxor(
                state,
                lshift(state, 5)
            )

        state =
            band(
                state,
                0xffffffff
            )

        return state,
               band(state, 0xff)
    end


    local function unprotect(
        protected,
        seed
    )

        local out = {}
        local state = seed
        local piece = {}
        local pieceCount = 0

        for i = 1, #protected do

            local keyByte

            state,
            keyByte =
                nextStreamByte(
                    state
                )

            pieceCount =
                pieceCount + 1

            piece[pieceCount] =
                string.char(
                    bxor(
                        protected:byte(i),
                        keyByte
                    )
                )

            if pieceCount >= 4096 then

                out[#out + 1] =
                    table.concat(
                        piece
                    )

                piece = {}
                pieceCount = 0
            end

        end

        if pieceCount > 0 then

            out[#out + 1] =
                table.concat(
                    piece
                )

        end

        return table.concat(
            out
        )
    end


    local function ensurePackage(originalOnly)

        if packageState.loaded then
            return true
        end

        if packageState.failed then
            return false
        end

        local packagePath = originalOnly and PACKAGE_PATH or meshAssetPath(PACKAGE_PATH)
        local bytes,
              readErr =
            mod:read(
                packagePath
            )

        if not bytes then

            mod.log:error(
                "Could not read Porygonal character package %s: %s",
                packagePath,
                tostring(readErr)
            )

            packageState.failed =
                true

            return false
        end

        if bytes:sub(1, 8)
            ~= PACKAGE_MAGIC then

            mod.log:error(
                "Invalid Porygonal character package signature"
            )

            packageState.failed =
                true

            return false
        end

        local version =
            readU32LE(
                bytes,
                9
            )

        local count =
            readU32LE(
                bytes,
                13
            )

        if version ~= PACKAGE_VERSION
            or not count then

            mod.log:error(
                "Unsupported Porygonal character package version: %s",
                tostring(version)
            )

            packageState.failed =
                true

            return false
        end

        local index = {}
        local cursor = 17

        for i = 1, count do

            local nameHash =
                readU32LE(
                    bytes,
                    cursor
                )

            local offset =
                readU32LE(
                    bytes,
                    cursor + 4
                )

            local packedSize =
                readU32LE(
                    bytes,
                    cursor + 8
                )

            local rawSize =
                readU32LE(
                    bytes,
                    cursor + 12
                )

            local check =
                readU32LE(
                    bytes,
                    cursor + 16
                )

            if not nameHash
                or not offset
                or not packedSize
                or not rawSize
                or not check then

                mod.log:error(
                    "Truncated Porygonal character package index"
                )

                packageState.failed =
                    true

                return false
            end

            index[nameHash] = {
                offset = offset,
                packedSize = packedSize,
                rawSize = rawSize,
                check = check
            }

            cursor =
                cursor + 20
        end

        packageState.bytes =
            bytes

        packageState.index =
            index

        packageState.loaded =
            true

        packageState.path = packagePath

        mod.log:info(
            "Porygonal character package V4 ready (%d assets)",
            count
        )

        return true
    end


    local function decodeMeshBinary(
        bytes,
        nameHash,
        expectedCheck
    )

        local vertexCount =
            readU32LE(
                bytes,
                1
            )

        local indexCount =
            readU32LE(
                bytes,
                5
            )

        if not vertexCount
            or not indexCount or vertexCount == 0 or indexCount == 0
            or indexCount % 3 ~= 0 then

            return nil,
                   "truncated mesh header"
        end

        local expectedSize =
            8
                + vertexCount * 24
                + indexCount * 2

        if #bytes ~= expectedSize then

            return nil,
                   "mesh binary size mismatch"
        end

        local calculatedCheck =
            band(
                vertexCount * 65537
                    + indexCount * 257
                    + nameHash,
                0xffffffff
            )

        calculatedCheck =
            u32(
                calculatedCheck
            )

        if calculatedCheck
            ~= expectedCheck then

            return nil,
                   "mesh metadata check failed"
        end

        local vertices = {}
        local cursor = 9

        for i = 1, vertexCount do

            local a =
                readS32LE(bytes, cursor)

            local b =
                readS32LE(bytes, cursor + 4)

            local c =
                readS32LE(bytes, cursor + 8)

            local d =
                readS32LE(bytes, cursor + 12)

            local e =
                readS32LE(bytes, cursor + 16)

            local f =
                readS32LE(bytes, cursor + 20)

            if not f then

                return nil,
                       "truncated vertex data"
            end

            vertices[i] = {
                a / FIXED_SCALE,
                b / FIXED_SCALE,
                c / FIXED_SCALE,
                d / FIXED_SCALE,
                e / FIXED_SCALE,
                f / FIXED_SCALE
            }

            cursor =
                cursor + 24
        end

        local indices = {}

        for i = 1, indexCount do

            local index =
                readU16LE(
                    bytes,
                    cursor
                )

            if not index or index < 1 or index > vertexCount then

                return nil,
                       "truncated index data"
            end

            indices[i] =
                index

            cursor =
                cursor + 2
        end

        return {
            vertices = vertices,
            indices = indices
        }
    end


    local function loadProtectedMesh(
        path
    )

        if not ensurePackage() then
            return nil
        end

        local nameHash =
            assetHash(
                path
            )

        local entry =
            packageState.index[
                nameHash
            ]

        -- A newer original PAK may contain an asset absent from the T048 batch.
        -- Decode that original once through the same loader, then restore the
        -- active batch state. No second persistent library/cache is introduced.
        if not entry and packageState.path ~= PACKAGE_PATH then
            local batchState = packageState
            packageState = {loaded = false, failed = false}
            local ok, result = pcall(function()
                if ensurePackage(true) then return loadProtectedMesh(path) end
            end)
            packageState = batchState
            if not ok then error(result) end
            return result
        end

        if not entry then

            mod.log:error(
                "Mesh is missing from Porygonal character package: %s",
                tostring(path)
            )

            return nil
        end

        local first =
            entry.offset + 1

        local last =
            entry.offset
                + entry.packedSize

        local protected =
            packageState.bytes:sub(
                first,
                last
            )

        if #protected
            ~= entry.packedSize then

            mod.log:error(
                "Truncated protected mesh chunk: %s",
                tostring(path)
            )

            return nil
        end

        local compressed =
            unprotect(
                protected,
                streamSeed(
                    nameHash,
                    entry.rawSize
                )
            )

        local okDecompress,
              binary =
            pcall(
                love.data.decompress,
                "string",
                "zlib",
                compressed
            )

        compressed = nil

        if not okDecompress
            or type(binary) ~= "string" then

            mod.log:error(
                "Could not decode protected mesh %s: %s",
                tostring(path),
                tostring(binary)
            )

            return nil
        end

        if #binary
            ~= entry.rawSize then

            mod.log:error(
                "Protected mesh size mismatch: %s",
                tostring(path)
            )

            return nil
        end

        local meshData,
              decodeErr =
            decodeMeshBinary(
                binary,
                nameHash,
                entry.check
            )

        binary = nil

        if not meshData then

            mod.log:error(
                "Could not reconstruct protected mesh %s: %s",
                tostring(path),
                tostring(decodeErr)
            )

            return nil
        end

        return meshData
    end


    ----------------------------------------------------------------
    -- Renderer-agnostic asset cache
    --
    -- IMPORTANT:
    -- This cache contains DATA only:
    -- vertices, indices and ImageData.
    --
    -- It does NOT contain Voxel3D meshes, Love2D Images, Mat4 objects,
    -- ShadowMap objects or any other renderer-specific GPU resource.
    ----------------------------------------------------------------

    local characterAssetRegistry
    local assetCache = {}
    local textureCache = {}
    local recolorCache = {}
    local ownedImages = {}
    local retired = false
    local flightHistory = setmetatable({}, {__mode = "k"})

    local function ownImage(data)
        ownedImages[data] = true
        return data
    end

    local function retire()
        if retired then return end
        retired = true
        for data in pairs(ownedImages) do
            -- Remove before release so even a failing release cannot run twice.
            ownedImages[data] = nil
            pcall(data.release, data)
        end
        assetCache = {}
        textureCache = {}
        recolorCache = {}
        flightHistory = setmetatable({}, {__mode = "k"})
        packageState.bytes, packageState.index = nil, nil
    end

    local EcosystemRegistry = loadLocalModule("ecosystem_registry.lua")
    assert(EcosystemRegistry, "Could not load Ecosystem visual registry")
    local OverworldPalettes = loadLocalModule("palettes/overworld_species.lua")
    local TcgRegistry = loadLocalModule("tcg_registry.lua")

    local function denseArray(value)
        if type(value) ~= "table" then return false end
        local count = #value
        if count == 0 then return false end
        local entries = 0
        for key in pairs(value) do
            if type(key) ~= "number" or key % 1 ~= 0
                or key < 1 or key > count then return false end
            entries = entries + 1
        end
        return entries == count
    end

    local function finite(value)
        return type(value) == "number" and value == value
            and value ~= math.huge and value ~= -math.huge
    end

    local function loadLuaMesh(path, registry)
        if not registry or not registry.allowsMesh(path) then return nil end
        -- The injected local loader compiles with Gen1Recomp's sandboxed load.
        local ok, data = pcall(loadLocalModule, meshAssetPath(path))
        if not ok or type(data) ~= "table"
            or not denseArray(data.vertices) or not denseArray(data.indices)
            or #data.indices % 3 ~= 0 then return nil end
        for _, vertex in ipairs(data.vertices) do
            if not denseArray(vertex) or #vertex ~= 6 then return nil end
            for i = 1, 6 do
                if not finite(vertex[i]) then return nil end
            end
        end
        for _, index in ipairs(data.indices) do
            if not finite(index) or index % 1 ~= 0
                or index < 1 or index > #data.vertices then return nil end
        end
        return data
    end

    local function ecosystemReplacementFor(npc, phase, mirror, facing, observedSprite)
        if not npc or type(npc.mapId) ~= "string" or type(npc.id) ~= "string"
            or not npc.def or npc.def.owner ~= "porygonal_ecosystem"
            then return nil, nil, "ecosystem_body" end
        if type(mod.find) ~= "function" then
            return nil, nil, "ecosystem_unavailable"
        end
        local ok, ecosystem = pcall(mod.find, "porygonal_ecosystem")
        local query = ok and ecosystem and ecosystem.exports
            and ecosystem.exports.creatureVisualData
        if type(query) ~= "function" then return nil, nil, "ecosystem_unavailable" end
        local valid, visual = pcall(query, npc.mapId, npc.id, npc)
        if not valid then return nil, nil, "ecosystem_unavailable" end
        if type(visual) ~= "table"
            or visual.mapId ~= npc.mapId or visual.npcId ~= npc.id
            or type(visual.creatureId) ~= "string"
            or not finite(visual.populationGeneration)
            or not finite(visual.bodyGeneration) then
            return nil, nil, "ecosystem_body"
        end
        if not denseArray(visual.colors) or #visual.colors ~= 4 then
            return nil, nil, "ecosystem_palette"
        end
        for i = 1, 4 do
            local color = visual.colors[i]
            if not denseArray(color) or #color ~= 3 then
                return nil, nil, "ecosystem_palette"
            end
            for j = 1, 3 do
                if not finite(color[j]) or color[j] < 0 or color[j] > 255 then
                    return nil, nil, "ecosystem_palette"
                end
            end
        end
        if observedSprite and npc.sprite ~= observedSprite then
            return nil, nil, "ecosystem_body"
        end
        local sprite = observedSprite or npc.sprite
        local replacement, reason = EcosystemRegistry.lookup(visual, phase, mirror, facing,
            sprite and sprite.def, npc.groundShadow)
        return replacement, visual.colors, reason, visual
    end

    local function captureBallReplacementFor(mapId, presentationId, observed)
        if type(mapId) ~= "string" or type(presentationId) ~= "string"
            or type(observed) ~= "table" or observed.mapId ~= mapId
            or observed.id ~= presentationId or observed.destroyed
            or type(mod.find) ~= "function" then return nil end
        local ok, ecosystem = pcall(mod.find, "porygonal_ecosystem")
        local query = ok and ecosystem and ecosystem.exports
            and ecosystem.exports.captureBallVisualData
        local summonQuery = ok and ecosystem and ecosystem.exports and ecosystem.exports.summonVisualData
        local valid, visual, summon
        if type(summonQuery)=="function" then
            valid,visual=pcall(summonQuery,mapId,presentationId,observed)
            summon=valid and type(visual)=="table" and visual.role=="held"
        end
        if not summon then
            if type(query) ~= "function" then return nil end
            valid, visual = pcall(query, mapId, presentationId, observed)
        end
        if not valid or type(visual) ~= "table" or visual.mapId ~= mapId
            or visual.presentationId ~= presentationId then return nil end
        -- Identity is independent of replacement readiness, including palette failure.
        local castingBall = visual.role == "projectile" or visual.role == "shake"
        if not denseArray(visual.colors) or #visual.colors ~= 4 then
            return nil, nil, castingBall
        end
        for _, color in ipairs(visual.colors) do
            if not denseArray(color) or #color ~= 3 then return nil, nil, castingBall end
            for _, value in ipairs(color) do
                if not finite(value) or value < 0 or value > 255 then
                    return nil, nil, castingBall
                end
            end
        end
        return EcosystemRegistry.lookupCaptureBall(visual), visual.colors, castingBall, visual.launch,
            summon and visual.facing or visual.visualFacing, visual.mounted, summon
    end


    ----------------------------------------------------------------
    -- Load texture ImageData
    ----------------------------------------------------------------

    local function loadTextureData(path)

        if retired then return nil end
        if textureCache[path] then return textureCache[path] end

        local bytes =
            mod:read(path)


        if not bytes then
            return nil
        end


        local fileData =
            love.filesystem.newFileData(
                bytes,
                path
            )


        local okImageData,
              imageData =

            pcall(
                love.image.newImageData,
                fileData
            )

        if fileData.release then fileData:release() end


        if not okImageData then

            mod.log:error(
                "Could not decode texture %s: %s",
                path,
                tostring(imageData)
            )

            return nil
        end


        textureCache[path] = ownImage(imageData)
        return imageData
    end


    ----------------------------------------------------------------
    -- Palette cache key
    ----------------------------------------------------------------

    local function paletteKey(colors)

        if not colors then
            return "raw"
        end


        local parts = {}


        for i = 1, 4 do

            local c =
                colors[i]


            if c then

                parts[#parts + 1] =
                    string.format("%.17g", c[1])

                parts[#parts + 1] =
                    string.format("%.17g", c[2])

                parts[#parts + 1] =
                    string.format("%.17g", c[3])

            else

                parts[#parts + 1] =
                    "nil"

            end

        end


        return table.concat(
            parts,
            ","
        )
    end


 ----------------------------------------------------------------
-- Resolve active character palette
--
-- Palette policy belongs to the active version resolver.
-- CharacterRuntime only requests the resolved colors.
----------------------------------------------------------------

local function resolveCharacterColors(
    sprite,
    colors
)

    return PaletteResolver.resolve(
        versionGroup,
        PaletteFX,
        sprite,
        colors
    )
end


    local function tcgReplacementFor(npc, phase, mirror, facing, sprite, colors)
        local def = npc and npc.def
        if not TcgRegistry or not def or def.tcgNpcId ~= 0x27
            or def.name ~= "PORYGONAL_TCG_BRITTANY"
            or def.sprite ~= "SPRITE_TCG_GIRL_BLUE"
            or type(npc.mapId) ~= "string" or type(def.index) ~= "number"
            or npc.id ~= npc.mapId .. "_obj_" .. def.index
            or npc.destroyed or npc.visible == false or npc.sprite ~= sprite
            or not sprite or not sprite.def or sprite.def.walker ~= true
            or sprite.def.frames ~= 6
            or sprite.def.paletteSource ~= "ROM:SpriteSheetPointerTable[1]"
            or type(mod.find) ~= "function" or not mod.world
            or type(mod.world.npc) ~= "function" then return nil end
        local ok, tcg = pcall(mod.find, "PORYGONAL_TCG")
        if not ok or not tcg then return nil end
        -- Public native lookup checks the current pool, including neighbor maps.
        -- Compare bodies so a stale captured pose cannot replace a rebuilt NPC.
        local live, handle = pcall(mod.world.npc, mod.world, npc.mapId, def.name)
        if not live or not handle or handle.npc ~= npc then return nil end
        local valid, resolved = pcall(resolveCharacterColors, sprite, npc.objPaletteOverride or colors)
        if not valid or not denseArray(resolved) or #resolved ~= 4 then return nil end
        for _, color in ipairs(resolved) do
            if not denseArray(color) or #color ~= 3 then return nil end
            for _, value in ipairs(color) do
                if not finite(value) or value < 0 or value > 255 then return nil end
            end
        end
        return TcgRegistry.lookup(phase, mirror, facing), resolved
    end


    ----------------------------------------------------------------
    -- Recolor shared four-shade texture as ImageData
    --
    -- No love.graphics.newImage() here:
    -- GPU texture creation belongs to the active renderer.
    ----------------------------------------------------------------

    local function buildPaletteImageData(
        sourceImageData,
        colors
    )

        local width,
              height =

            sourceImageData:getDimensions()


        local output =
            ownImage(love.image.newImageData(
                width,
                height
            ))


        for y = 0, height - 1 do

            for x = 0, width - 1 do

                local r,
                      g,
                      b,
                      a =

                    sourceImageData:getPixel(
                        x,
                        y
                    )


                r,
                g,
                b,
                a =

                    TileRenderer.recolorSample(
                        r,
                        g,
                        b,
                        a,
                        colors
                    )


                output:setPixel(
                    x,
                    y,
                    r,
                    g,
                    b,
                    a
                )

            end

        end


        return output
    end


    ----------------------------------------------------------------
    -- Build renderer-agnostic mirrored geometry
    --
    -- X is negated and triangle winding is reversed so a renderer can
    -- safely use back-face culling on the mirrored model.
    ----------------------------------------------------------------

    local function buildMirroredMeshData(
        vertices,
        indices
    )

        local mirroredVertices = {}
        local mirroredIndices = {}


        for i, vertex in ipairs(vertices) do

            mirroredVertices[i] = {
                -vertex[1],
                vertex[2],
                vertex[3],
                vertex[4],
                vertex[5],
                vertex[6]
            }

        end


        for i = 1, #indices, 3 do

            local a =
                indices[i]

            local b =
                indices[i + 1]

            local c =
                indices[i + 2]


            mirroredIndices[#mirroredIndices + 1] =
                a

            mirroredIndices[#mirroredIndices + 1] =
                c

            mirroredIndices[#mirroredIndices + 1] =
                b

        end


        return mirroredVertices,
               mirroredIndices
    end


    ----------------------------------------------------------------
    -- Load one Porygonal asset PACKAGE
    --
    -- The returned package is renderer-agnostic.
    ----------------------------------------------------------------

    local function loadAsset(definition)

        if retired then return nil end

        if not definition
            or not definition.mesh then

            return nil
        end


        local key =
            tostring(definition.meshSource or "v4") .. "|"
            .. tostring(definition.paletteMode) .. "|"
            .. tostring(definition.mesh)
            .. "|"
            .. tostring(definition.texture)


        if assetCache[key] ~= nil then

            if assetCache[key] == false then
                return nil
            end


            return assetCache[key]
        end


        local meshData
        if definition.meshSource == "ecosystem_lua" then
            meshData = loadLuaMesh(definition.mesh, EcosystemRegistry)
        elseif definition.meshSource == "character_lua" then
            meshData = loadLuaMesh(definition.mesh, characterAssetRegistry)
        elseif definition.meshSource == "tcg_lua" then
            meshData = loadLuaMesh(definition.mesh, TcgRegistry)
        elseif definition.meshSource == nil then
            meshData = loadProtectedMesh(definition.mesh)
        end


        if not meshData then

            assetCache[key] =
                false

            return nil
        end


        if not meshData.vertices
            or not meshData.indices then

            mod.log:error(
                "Invalid mesh data: %s",
                tostring(definition.mesh)
            )


            assetCache[key] =
                false

            return nil
        end


        local mirroredVertices,
              mirroredIndices =

            buildMirroredMeshData(
                meshData.vertices,
                meshData.indices
            )


        local textureData =
            loadTextureData(
                definition.texture
            )


        if not textureData then

            assetCache[key] =
                false

            return nil
        end


        -- Recoloring depends on the source texture and palette, never the mesh.
        recolorCache[textureData] = recolorCache[textureData] or {}
        local asset = {

            vertices =
                meshData.vertices,

            indices =
                meshData.indices,

            mirroredVertices =
                mirroredVertices,

            mirroredIndices =
                mirroredIndices,

            textureData =
                textureData,

            paletteMode =
                definition.paletteMode,

            paletteImageData =
                recolorCache[textureData]
        }


        assetCache[key] =
            asset


        mod.log:info(
            "Loaded Porygonal asset package: %s",
            tostring(definition.mesh)
        )


        return asset
    end


    ----------------------------------------------------------------
    -- Palette-aware texture DATA
    --
    -- Returns:
    --   ImageData
    --   stable cache key for the renderer's own GPU texture cache
    ----------------------------------------------------------------

    local function textureDataFor(
        asset,
        sprite,
        colors
    )

        if retired then return nil end

        if asset.paletteMode
            ~= "gen1" then

            return asset.textureData,
                   "raw"
        end


        local resolvedColors =
            resolveCharacterColors(
                sprite,
                colors
            )


        if not resolvedColors then

            return asset.textureData,
                   "raw"
        end


        local key =
            paletteKey(
                resolvedColors
            )


        if asset.paletteImageData[key] then

            return asset.paletteImageData[key],
                   key
        end


        local imageData =
            buildPaletteImageData(
                asset.textureData,
                resolvedColors
            )


        asset.paletteImageData[key] =
            imageData


        return imageData,
               key
    end


    ----------------------------------------------------------------
    -- Original Gen1 sprite pose -> Porygonal identity
    ----------------------------------------------------------------

    local function getSpritePose(
        sprite,
        facing,
        phase,
        flip
    )

        if not sprite
            or not sprite.def then

            return nil,
                   nil,
                   false
        end


        local def =
            sprite.def


        local frame = 0
        local mirror = false


        if (def.frames or 1) > 1 then

            if def.walker
                and phase == 1 then

                frame =
                    SR.WALK[facing]

            else

                frame =
                    SR.STAND[facing]

            end


            --------------------------------------------------------
            -- 3D gait mirror
            --
            -- Keep the original directional mirror:
            --   left  = normal mesh
            --   right = mirrored mesh
            --
            -- But let the game's alternating `flip` drive the WALK gait
            -- in every direction, not only north/south.
            --
            -- This preserves the original result for up/down while giving
            -- east/west a complete alternating left/right step cycle.
            --
            -- XOR is important for RIGHT:
            --   direction mirror = true
            --   gait flip        = true
            --   final mirror     = false
            --------------------------------------------------------

            local directionMirror =
                facing == "right"


            local gaitMirror =
                def.walker
                and phase == 1
                and flip


            mirror =
                directionMirror
                ~= gaitMirror

        end


        return def.id,
               frame,
               mirror
    end


    -- ENG-T052's one native owner and exact ECO-T041 appearance identify Aim;
    -- image paths alone cannot establish its identity. No Ball export is used.
    local function captureAimReplacementFor(mapId, presentationId, observed, colors)
        if type(observed) ~= "table" or type(presentationId) ~= "string"
            or not presentationId:match("^porygonal_ecosystem_presentation_%d+$")
            or observed.id ~= presentationId or observed.mapId ~= mapId
            or observed.destroyed or observed.visible == false
            or type(mod.find) ~= "function" then return nil end
        local ok, ecosystem = pcall(mod.find, "porygonal_ecosystem")
        if not ok or not ecosystem then return nil end
        local layers = observed.renderLayers
        if not denseArray(layers) or #layers ~= 2 then return nil end
        for i, identity in ipairs({{"ECO_AIM_BACK", "beforeActors"},
                                   {"ECO_AIM_FRONT", "afterActors"}}) do
            local layer = layers[i]
            if type(layer) ~= "table" or layer.spriteId ~= identity[1]
                or layer.phase ~= identity[2] or layer.index ~= i
                or not layer.sprite or not layer.sprite.def
                or layer.sprite.def.paletteSource ~= "ROM:SpriteSheetPointerTable[0]"
                then return nil end
        end
        -- Resolve both native layer sprites with the existing version policy.
        -- An absent/malformed palette must never select the raw gray texture.
        if observed.objPaletteOverride then return nil end
        local resolved = {}
        for i, layer in ipairs(layers) do
            resolved[i] = resolveCharacterColors(layer.sprite, colors)
            if not denseArray(resolved[i]) or #resolved[i] ~= 4 then return nil end
            for _, color in ipairs(resolved[i]) do
                if not denseArray(color) or #color ~= 3 then return nil end
                for _, value in ipairs(color) do
                    if not finite(value) or value < 0 or value > 255 then return nil end
                end
            end
        end
        if paletteKey(resolved[1]) ~= paletteKey(resolved[2]) then return nil end
        return EcosystemRegistry.lookupCaptureAim(), resolved[1]
    end

    ----------------------------------------------------------------
    -- Public CPU contract. The facade owns no renderer state and observes
    -- pose once; all subsequent decisions use that single observation.
    ----------------------------------------------------------------
    local charactersAPI
    local function createCharactersAPI(Registry)
        local function speciesColors(species)
            return PaletteFX.effectiveColors(OverworldPalettes.resolve(species))
        end
        if charactersAPI then return charactersAPI end
        characterAssetRegistry = Registry
        local geometryKeys, textureKeys = {}, {}
        local captureOrigins = setmetatable({}, {__mode = "k"})
        local captureCenters = setmetatable({}, {__mode = "k"})
        local function captureCenter(asset)
            if not captureCenters[asset] then
                local lo, hi = {math.huge,math.huge,math.huge}, {-math.huge,-math.huge,-math.huge}
                for _, vertex in ipairs(asset.vertices) do
                    for i=1,3 do lo[i]=math.min(lo[i],vertex[i]); hi[i]=math.max(hi[i],vertex[i]) end
                end
                captureCenters[asset] = {(lo[1]+hi[1])/2,(lo[2]+hi[2])/2,(lo[3]+hi[3])/2}
            end
            return captureCenters[asset]
        end
        local nextGeometry, nextTexture = 0, 0
        local yaw = {down = 0, right = math.pi / 2,
                     up = math.pi, left = -math.pi / 2,
                     SE = math.pi / 4, NE = 3 * math.pi / 4,
                     NW = -3 * math.pi / 4, SW = -math.pi / 4}

        local function result(status, reason)
            return {status = status, reason = reason}
        end

        local function validColors(colors)
            if not denseArray(colors) or #colors ~= 4 then return false end
            for _, color in ipairs(colors) do
                if not denseArray(color) or #color ~= 3 then return false end
                for _, value in ipairs(color) do
                    if not finite(value) or value < 0 or value > 255 then return false end
                end
            end
            return true
        end

        local function resolve(actor, context)
            if type(actor) ~= "table" or type(context) ~= "table"
                or type(context.state) ~= "table" or not finite(context.time)
                or (context.sourceMap ~= nil and type(context.sourceMap) ~= "table") then
                return result("error", "invalid_input")
            end
            local state = context.state
            local isPlayer = actor == state.player
            local isEcosystem = not isPlayer and actor.def
                and actor.def.owner == "porygonal_ecosystem"
            -- Gameplay visibility only; camera/OAM culling belongs to consumers.
            if actor.visible == false or actor.destroyed
                or (isPlayer and (state.playerHidden or state.flyAnim or state.flyArrive)) then
                return result("hidden", "native_visibility")
            end
            if type(actor.pose) ~= "function" then return result("error", "invalid_actor") end
            local sprite, px, posedY, facing, phase, flip = actor:pose()
            if sprite == nil then return result("hidden", "native_pose_hidden") end
            if type(sprite) ~= "table" or type(sprite.def) ~= "table"
                or not finite(px) or not finite(posedY) or not finite(actor.py)
                or type(facing) ~= "string" or not finite(phase)
                or type(flip) ~= "boolean" then
                return result("error", "invalid_pose")
            end
            -- Native pose facing remains cardinal. Diagonal orientation comes
            -- only from the exact override selected by native appearance policy.
            if facing ~= "down" and facing ~= "up" and facing ~= "left" and facing ~= "right" then
                return result("unsupported", "non_cardinal")
            end
            local id, frame, mirror = getSpritePose(sprite, facing, phase, flip)
            local overridden, token
            if isPlayer and type(actor.hasAppearanceOverride) == "function" then
                overridden, token = actor:hasAppearanceOverride()
            end
            local diagonal, captureAppearance
            if overridden and token and token.sprite == sprite then
                diagonal = Registry.lookupDiagonalAppearance(token.spriteId)
                captureAppearance = EcosystemRegistry.lookupPlayerAppearance(
                    token.spriteId, mirror, facing, true)
            end
            -- Special native bodies use the same registry as the adapters.
            -- Selected appearance overrides still retain their existing priority.
            local special = isPlayer and not overridden
                and (actor.surfing or actor.onBike or actor.fishing)
            if isPlayer and (actor.spinning or actor.holeSink
                or ((actor.surfing or actor.onBike or actor.fishing) and not special and not captureAppearance)
                or (not diagonal and not captureAppearance
                    and (overridden or (sprite ~= actor.sprite and not special)))) then
                return result("unsupported", "special_appearance")
            end
            if actor.frameOverride ~= nil or (sprite.cellFrames and not diagonal and not captureAppearance)
                or (not isPlayer and actor.def and actor.def.owner ~= nil and not isEcosystem) then
                return result("unsupported", "special_appearance")
            end
            if not isEcosystem and not diagonal and not captureAppearance and not special and not Registry.characters[id] then
                return result("missing_model", "unassigned_identity")
            end
            if sprite.def.trueColor then return result("unsupported", "true_color") end
            local frames = sprite.def.frames or 1
            if (frames ~= 1 and frames ~= 3 and frames ~= 6)
                or (sprite.def.walker and frames ~= 6)
                or (diagonal and (frames ~= 1 or sprite.def.walker))
                or (phase ~= 0 and phase ~= 1) then
                return result("missing_pose", "native_pose")
            end
            -- The explicit diagonal phase and mirror replace native gait;
            -- neither the native phase nor flip alternates its feet again.
            local replacement, ecosystemColors, visual
            if isEcosystem then
                local reason
                replacement, ecosystemColors, reason, visual =
                    ecosystemReplacementFor(actor, phase, mirror, facing, sprite)
                if not replacement then
                    local status = reason == "ecosystem_species" and "missing_model"
                        or (reason == "ecosystem_pose" or reason == "ecosystem_state") and "missing_pose"
                        or (reason == "ecosystem_palette" or reason == "ecosystem_unavailable")
                            and "resource_unavailable" or "unsupported"
                    return result(status, reason)
                end
                local source = context.sourceMap or state.map
                if source and source.id ~= visual.mapId then
                    return result("unsupported", "ecosystem_body")
                end
            else
                replacement = diagonal or captureAppearance or Registry.lookup(id, frame, mirror, facing, {
                    isPlayer = isPlayer, fishing = isPlayer and actor.fishing,
                    spriteDef = sprite.def, spriteImage = sprite.def.image
                })
            end
            if not replacement then return result("missing_pose", "registry_pose") end
            local mountedCapture = isPlayer and actor.surfing and captureAppearance and not captureAppearance.summonPose
            if mountedCapture then
                replacement=Registry.lookupSurfCapture(captureAppearance.capturePose,phase,mirror,captureAppearance.facing)
            end
            local composite = (mountedCapture or (special and not actor.fishing and actor.surfing))
                and replacement.type == "composite"
            local singleSpecial = special and ((actor.fishing and replacement.type == "fishing")
                or (not actor.fishing and actor.onBike and replacement.type == "bike"))
            if special and not composite and not singleSpecial then
                return result("unsupported", "special_appearance")
            end
            if (replacement.type and not composite and not singleSpecial)
                or (not composite and not replacement.asset)
                or (composite and (type(replacement.parts) ~= "table" or #replacement.parts ~= 2)) then
                return result("unsupported", "artistic_path")
            end
            -- Registry static definitions fix facing and disable reflection.
            facing = replacement.facing or facing
            mirror = replacement.mirror
            if not yaw[facing] then return result("unsupported", "artistic_path") end
            local angle = yaw[facing]
            if isEcosystem and replacement.flight_heading then
                local source, view = context.sourceMap or state.map, state.map
                local previous = flightHistory[actor]
                local appearance = sprite.def
                local motion = {creatureId = visual.creatureId,
                    populationGeneration = visual.populationGeneration,
                    bodyGeneration = visual.bodyGeneration, mapId = visual.mapId,
                    npcId = visual.npcId, source = source, sourceId = source and source.id,
                    view = view, viewId = view and view.id, sprite = sprite,
                    appearance = appearance, image = appearance.image,
                    appearanceId = actor.appearance, walker = appearance.walker,
                    frames = appearance.frames}
                if previous then
                    local matches = true
                    for key, value in pairs(motion) do
                        if previous[key] ~= value then matches = false; break end
                    end
                    -- Optional fields can disappear as well as change.
                    if previous.appearanceId ~= motion.appearanceId
                        or previous.source ~= source or previous.view ~= view
                        or previous.sourceId ~= motion.sourceId or previous.viewId ~= motion.viewId
                        then matches = false end
                    if matches then motion.angle = previous.angle end
                end
                local segment = actor.directMovement
                if actor.moving and type(segment) == "table" and finite(segment.dx)
                    and finite(segment.dy) and (segment.dx ~= 0 or segment.dy ~= 0) then
                    motion.angle = math.atan2(segment.dx, segment.dy)
                end
                angle = motion.angle or angle
                flightHistory[actor] = motion
            else
                flightHistory[actor] = nil
            end

            local function nativeColors()
                if PaletteFX.customRamp then
                    return PaletteFX.effectiveColors(context.mapColors)
                elseif PaletteFX.usesGbcPack() then
                    -- Native Gen1 OBJ overrides apply in ADVANCED only.
                    return resolveCharacterColors(sprite, sprite.gen1ObjColors or actor.objPaletteOverride)
                elseif PaletteFX.usesSpriteObp() then
                    return PaletteFX.ogObjWorld()
                else
                    return PaletteFX.effectiveColors(context.mapColors)
                end
            end
            local paletteOK, colors
            if isEcosystem then paletteOK, colors = true, ecosystemColors
            else paletteOK, colors = pcall(nativeColors) end
            if not paletteOK or not validColors(colors) then
                return result("resource_unavailable", "native_palette")
            end
            local sx, sy, sz = 1, 1, 1
            local cfg = Registry.idle_animation or {}
            -- Player alone exposes stepLanded. NPC marching animates in place.
            -- No position history: repeat resolutions cannot advance animation.
            local moving = actor.moving and (isPlayer or not actor.marching)
            if cfg.enabled ~= false and replacement.idle_animation ~= false and not composite
                and not moving and not (isPlayer and actor.stepLanded) then
                local key = tostring(actor.id or (actor.def and actor.def.name) or actor)
                local number = tonumber(key:match("(%d+)%D*$"))
                local unit
                if number then unit = (number * 0.61803398875) % 1
                else
                    local hash = 17
                    for i = 1, #key do hash = (hash * 131 + key:byte(i)) % 104729 end
                    unit = hash / 104729
                end
                local b = (math.sin((context.time + 1 + unit)
                    * (cfg.speed or 1.15) * 2 * math.pi) + 1) * 0.5
                sy = 1 + b * (cfg.scale_y or 0.012)
                sx = 1 - b * (cfg.scale_xz or 0.003)
                sz = sx
            end
            -- Same local transforms as the adapters: R * S for a single body,
            -- R * T(part) for Surf (no procedural breathing on composites).
            local c, s = math.cos(angle), math.sin(angle)
            local elements = {}
            local parts = composite and replacement.parts
                or {{asset = replacement.asset, mirror = mirror}}
            if replacement.christmasHat then
                parts[#parts + 1] = {asset = replacement.christmasHat.asset,
                    mirror = mirror, paletteSprite = replacement.christmasHat.paletteSprite}
            end
            local floating, rider = replacement.floating_offset or {}, replacement.rider_offset or {}
            for _, part in ipairs(parts) do
                local assetOK, asset = pcall(loadAsset, part.asset)
                if not assetOK or not asset then return result("resource_unavailable", "asset") end
                local partColors = colors
                if part.paletteSprite then
                    local ok, resolved = pcall(function()
                        local def = require("data.generated.sprites")[part.paletteSprite]
                        return PaletteFX.spriteObp(def, part.paletteSprite)
                    end)
                    if not ok or not validColors(resolved) then
                        return result("resource_unavailable", "native_palette")
                    end
                    partColors = resolved
                end
                local textureOK, imageData = pcall(textureDataFor, asset, sprite, partColors)
                if not textureOK or not imageData then return result("resource_unavailable", "texture") end
                local vertices = part.mirror and asset.mirroredVertices or asset.vertices
                local indices = part.mirror and asset.mirroredIndices or asset.indices
                if not geometryKeys[vertices] then
                    nextGeometry = nextGeometry + 1
                    geometryKeys[vertices] = "g" .. nextGeometry
                end
                if not textureKeys[imageData] then
                    nextTexture = nextTexture + 1
                    textureKeys[imageData] = "t" .. nextTexture
                end
                local ox, oy, oz = 0, replacement.offsetY or 0, 0
                if composite then
                    ox, oy, oz = floating.x or 0, floating.y or 0, floating.z or 0
                    if part.role == "rider" then
                        ox, oy, oz = ox + (rider.x or 0), oy + (rider.y or 0), oz + (rider.z or 0)
                    end
                end
                elements[#elements + 1] = {
                    geometry = {key = geometryKeys[vertices], vertices = vertices, indices = indices},
                    texture = {key = textureKeys[imageData], imageData = imageData},
                    localTransform = {c*sx, 0, s*sz, c*ox + s*oz, 0, sy, 0, oy,
                                      -s*sx, 0, c*sz, -s*ox + c*oz, 0, 0, 0, 1}
                }
            end
            return {
                status = "resolved",
                nativeOrigin = {x = px, z = actor.py, lift = actor.py - posedY},
                anchorOffset = {x = 8, y = 0, z = 8},
                -- Optional v1 contract: the spatial rotation already baked in
                -- these local matrices. Consumers may replace ONLY that yaw.
                -- Local mirrors/gait and artistic composition remain resolved.
                locomotionReferenceYaw = isPlayer and not captureAppearance
                    and not actor.fishing and (not overridden or diagonal~=nil) and angle or nil,
                elements = elements
            }
        end

        -- Native Fly is an independent presentation, not a synthetic actor.
        -- Phase lengths mirror OverworldController's 60 Hz counters. No history
        -- or wall clock: reconstruction and same-map arrivals need no detection.
        local function resolveFly(context)
            if type(context) ~= "table" or type(context.state) ~= "table"
                or not finite(context.time)
                or (context.sourceMap ~= nil and type(context.sourceMap) ~= "table") then
                return result("error", "invalid_input")
            end
            local state = context.state
            if state.flyFade or state.playerHidden
                or not (state.flyAnim or state.flyArrive) then
                return result("hidden", "native_visibility")
            end
            local player = state.player
            if type(player) ~= "table" or not finite(player.px) or not finite(player.py) then
                return result("error", "invalid_actor")
            end
            local cfg = Registry.fly_animation or {}
            local x, y, angle, frames = 0, 0, math.pi / 2, 0
            if state.flyArrive then
                local t = state.flyArrive.t
                if not finite(t) or t < 0 then return result("error", "invalid_input") end
                if t >= 36 then return result("hidden", "native_visibility") end
                -- Fit the historical approach/settle ratio into 36 native frames.
                local landing = math.max(cfg.landing_duration or 0.80, 0.001)
                local settle = math.max(cfg.settle or 0.18, 0)
                local p = math.min(1, t / (36 * landing / (landing + settle)))
                local remaining = (1 - p) * (1 - p)
                x = (cfg.landing_distance or 64) * remaining
                y = (cfg.landing_height or 28) * remaining
                angle, frames = -math.pi / 2, t
            else
                local anim = state.flyAnim
                local t = anim.t
                if not finite(t) or t < 0 then return result("error", "invalid_input") end
                local distance, height = cfg.departure_distance or 64, cfg.departure_height or 28
                if anim.phase == "flap" then
                    if t >= 24 then return result("hidden", "native_visibility") end
                    frames = t
                elseif anim.phase == "path1" then
                    if t >= 36 then return result("hidden", "native_visibility") end
                    x, y, frames = distance * t / 36, height * t / 36, 24 + t
                elseif anim.phase == "hold" then
                    if t >= 40 then return result("hidden", "native_visibility") end
                    x, y, frames = distance, height, 60 + t
                elseif anim.phase == "path2" then
                    if t >= 33 then return result("hidden", "native_visibility") end
                    local returnDistance = cfg.return_distance or distance
                    x = returnDistance * (1 - 2 * t / 33)
                    y = height + ((cfg.return_height or 45) - height) * t / 33
                    angle, frames = -math.pi / 2, 100 + t
                else
                    return result("hidden", "native_visibility")
                end
            end
            -- One shared pose every three logical frames = historical 0.05 s.
            local pose = math.floor(frames / 3) % 2 == 0 and "idle" or "walk"
            local definition = Registry.lookupFly(pose,context.mounts and context.mounts.fly,EcosystemRegistry)
            if not definition or not definition.parts or #definition.parts ~= 2 then
                return result("missing_pose", "registry_pose")
            end
            local sprite = player.sprite
            local function colorsForPart(part)
                local role=part.role
                if part.paletteSprite then
                    local def = require("data.generated.sprites")[part.paletteSprite]
                    return PaletteFX.spriteObp(def, part.paletteSprite)
                elseif role == "balloons" then
                    return PaletteFX.effectiveColors(part.palette)
                elseif role == "rider" then
                    -- Match the ordinary player's native OBJ/custom-ramp policy.
                    if PaletteFX.customRamp then
                        return PaletteFX.effectiveColors(context.mapColors)
                    elseif PaletteFX.usesGbcPack() then
                        return resolveCharacterColors(sprite, sprite.gen1ObjColors or player.objPaletteOverride)
                    elseif PaletteFX.usesSpriteObp() then
                        return PaletteFX.ogObjWorld()
                    end
                elseif definition.mountSpecies then
                    return speciesColors(definition.mountSpecies)
                elseif PaletteFX.usesGbcPack() then
                    -- Historical Fly mount: colorsForMap supplied nil in ADVANCED,
                    -- so the version resolver selected this sprite's own OBP/seed.
                    return resolveCharacterColors(sprite, nil)
                end
                return PaletteFX.effectiveColors(context.mapColors)
            end
            local floating, rider = definition.flying_offset or {}, definition.rider_offset or {}
            local c, s = math.cos(angle), math.sin(angle)
            local elements = {}
            local parts={definition.parts[1],definition.parts[2]}
            if definition.balloons then parts[#parts+1]=definition.balloons end
            if definition.christmasHat then parts[#parts+1]=definition.christmasHat end
            for _, part in ipairs(parts) do
                local paletteOK, colors = pcall(colorsForPart, part)
                if not paletteOK or not validColors(colors) then
                    return result("resource_unavailable", "native_palette")
                end
                local assetOK, asset = pcall(loadAsset, part.asset)
                if not assetOK or not asset then return result("resource_unavailable", "asset") end
                local textureOK, imageData = pcall(textureDataFor, asset, sprite, colors)
                if not textureOK or not imageData then return result("resource_unavailable", "texture") end
                local vertices, indices = asset.vertices, asset.indices
                if not geometryKeys[vertices] then
                    nextGeometry = nextGeometry + 1
                    geometryKeys[vertices] = "g" .. nextGeometry
                end
                if not textureKeys[imageData] then
                    nextTexture = nextTexture + 1
                    textureKeys[imageData] = "t" .. nextTexture
                end
                local ox, oy, oz = floating.x or 0, floating.y or 0, floating.z or 0
                if part.role == "rider" then
                    ox, oy, oz = ox + (rider.x or 0), oy + (rider.y or 0), oz + (rider.z or 0)
                end
                elements[#elements + 1] = {
                    geometry = {key = geometryKeys[vertices], vertices = vertices, indices = indices},
                    texture = {key = textureKeys[imageData], imageData = imageData},
                    -- T(trajectory) * R(yaw) * T(part): offsets turn together.
                    localTransform = {c, 0, s, x + c*ox + s*oz,
                                      0, 1, 0, y + oy,
                                      -s, 0, c, -s*ox + c*oz, 0, 0, 0, 1}
                }
            end
            return {status = "resolved", nativeOrigin = {x = player.px, z = player.py, lift = 0},
                anchorOffset = {x = 8, y = 0, z = 8}, elements = elements}
        end

        -- Independent CPU assembly: OWE owns world position and lifecycle.
        local function resolveMounted(context, request)
            if type(context) ~= "table" or type(context.state) ~= "table"
                or not finite(context.time)
                or (context.sourceMap ~= nil and type(context.sourceMap) ~= "table")
                or type(request) ~= "table" or (request.pose == nil and not finite(request.time))
                or not yaw[request.facing] then
                return result("error", "invalid_input")
            end
            local player = context.state.player
            if type(player) ~= "table" or type(player.sprite) ~= "table" then
                return result("error", "invalid_actor")
            end
            local angle = yaw[request.facing]
            local pose = request.pose or (math.floor(request.time / 0.05) % 2 == 0 and "idle" or "walk")
            if pose ~= "idle" and pose ~= "walk" then return result("missing_pose", "mounted_pose") end
            if request.riderPose ~= nil and request.riderPose ~= "aim" and request.riderPose ~= "throw" then
                return result("missing_pose", "mounted_rider_pose")
            end
            local selection=request.mount or (context.mounts and context.mounts.fly)
            local definition = Registry.lookupFly(pose,selection,EcosystemRegistry,request.riderPose)
            if not definition or not definition.parts or #definition.parts ~= 2 then
                return result("missing_pose", "registry_pose")
            end
            local sprite = player.sprite
            local function colorsForPart(part)
                local role=part.role
                if part.paletteSprite then
                    local def = require("data.generated.sprites")[part.paletteSprite]
                    return PaletteFX.spriteObp(def, part.paletteSprite)
                elseif role == "balloons" then
                    return PaletteFX.effectiveColors(part.palette)
                elseif role == "rider" then
                    -- Match the ordinary player's native OBJ/custom-ramp policy.
                    if PaletteFX.customRamp then
                        return PaletteFX.effectiveColors(context.mapColors)
                    elseif PaletteFX.usesGbcPack() then
                        return resolveCharacterColors(sprite, sprite.gen1ObjColors or player.objPaletteOverride)
                    elseif PaletteFX.usesSpriteObp() then
                        return PaletteFX.ogObjWorld()
                    end
                elseif definition.mountSpecies then
                    return speciesColors(definition.mountSpecies)
                elseif PaletteFX.usesGbcPack() then
                    -- Historical Fly mount: colorsForMap supplied nil in ADVANCED,
                    -- so the version resolver selected this sprite's own OBP/seed.
                    return resolveCharacterColors(sprite, nil)
                end
                return PaletteFX.effectiveColors(context.mapColors)
            end
            local floating, rider = definition.flying_offset or {}, definition.rider_offset or {}
            local c, s = math.cos(angle), math.sin(angle)
            local elements = {}
            local parts={definition.parts[1],definition.parts[2]}
            if definition.balloons then parts[#parts+1]=definition.balloons end
            if definition.christmasHat then parts[#parts+1]=definition.christmasHat end
            for _, part in ipairs(parts) do
                local paletteOK, colors = pcall(colorsForPart, part)
                if not paletteOK or not validColors(colors) then
                    return result("resource_unavailable", "native_palette")
                end
                local assetOK, asset = pcall(loadAsset, part.asset)
                if not assetOK or not asset then return result("resource_unavailable", "asset") end
                local textureOK, imageData = pcall(textureDataFor, asset, sprite, colors)
                if not textureOK or not imageData then return result("resource_unavailable", "texture") end
                local vertices, indices = asset.vertices, asset.indices
                if not geometryKeys[vertices] then
                    nextGeometry = nextGeometry + 1
                    geometryKeys[vertices] = "g" .. nextGeometry
                end
                if not textureKeys[imageData] then
                    nextTexture = nextTexture + 1
                    textureKeys[imageData] = "t" .. nextTexture
                end
                local ox, oy, oz = floating.x or 0, floating.y or 0, floating.z or 0
                if part.role == "rider" then
                    ox, oy, oz = ox + (rider.x or 0), oy + (rider.y or 0), oz + (rider.z or 0)
                end
                elements[#elements + 1] = {
                    geometry = {key = geometryKeys[vertices], vertices = vertices, indices = indices},
                    texture = {key = textureKeys[imageData], imageData = imageData},
                    -- R(yaw) * T(part); consumer applies its world anchor once.
                    localTransform = {c, 0, s, c*ox + s*oz,
                                      0, 1, 0, oy,
                                      -s, 0, c, -s*ox + c*oz, 0, 0, 0, 1}
                }
            end
            return {status = "resolved", nativeOrigin = {x = 0, z = 0, lift = 0},
                anchorOffset = {x = 0, y = 0, z = 0}, elements = elements,
                flightPitchScale = definition.flightPitchScale}
        end

        local function resolveRepresentation(request)
            if type(request) ~= "table" or type(request.species) ~= "string"
                or type(request.pose) ~= "string" then
                return result("error", "invalid_input")
            end
            -- Reject unsupported descriptor fields rather than silently ignoring
            -- variants, native identities or placement supplied by a consumer.
            for key in pairs(request) do
                if key ~= "species" and key ~= "pose" and key ~= "palette" then
                    return result("unsupported", "representation_field")
                end
            end
            local definition, status = EcosystemRegistry.lookupRepresentation(request.species, request.pose)
            if not definition then return result(status, "registry_representation") end
            if not validColors(request.palette) then
                return result("resource_unavailable", "representation_palette")
            end
            local assetOK, asset = pcall(loadAsset, definition.asset)
            if not assetOK or not asset then return result("resource_unavailable", "asset") end
            local textureOK, imageData = pcall(textureDataFor, asset, nil, request.palette)
            if not textureOK or not imageData then return result("resource_unavailable", "texture") end
            local vertices = asset.vertices
            if not geometryKeys[vertices] then
                nextGeometry = nextGeometry + 1
                geometryKeys[vertices] = "g" .. nextGeometry
            end
            if not textureKeys[imageData] then
                nextTexture = nextTexture + 1
                textureKeys[imageData] = "t" .. nextTexture
            end
            return {status = "resolved", nativeOrigin = {x = 0, z = 0, lift = 0},
                anchorOffset = {x = 0, y = 0, z = 0}, elements = {{
                    geometry = {key = geometryKeys[vertices], vertices = vertices, indices = asset.indices},
                    texture = {key = textureKeys[imageData], imageData = imageData},
                    -- Existing authored mesh coordinates; consumer supplies R/T.
                    localTransform = {1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1}
                }}}
        end

        -- Optional v1 capability for real native PresentationObjects. Positions
        -- and phase belong to Ecosystem; only historical artistic transforms live here.
        local function resolveCapturePresentation(object, context)
            if type(object) ~= "table" or type(context) ~= "table"
                or type(context.state) ~= "table" or not finite(context.time)
                or (context.sourceMap ~= nil and type(context.sourceMap) ~= "table") then
                return result("error", "invalid_input")
            end
            local state, source = context.state, context.sourceMap or context.state.map
            if object.destroyed or object.visible == false then
                return result("hidden", "native_visibility")
            end
            if type(source) ~= "table" or type(source.id) ~= "string"
                or source.id ~= object.mapId or type(object.id) ~= "string" then
                return result("unsupported", "capture_object")
            end
            local present = false
            for _, current in ipairs(state.presentations and state.presentations[source.id] or {}) do
                if current == object then present = true; break end
            end
            if not present then return result("hidden", "capture_removed") end
            if not finite(object.px) or not finite(object.py) or not finite(object.visualElevation)
                or object.visualElevation < 0 or type(object.sprite) ~= "table" then
                return result("error", "invalid_pose")
            end
            local replacement, colors, casting, launch, visualFacing, mounted, summon
            local aim = object.renderLayers ~= nil
            if aim then
                local mapColors
                if not PaletteFX.usesGbcPack() then mapColors = PaletteFX.effectiveColors(context.mapColors) end
                replacement, colors = captureAimReplacementFor(source.id, object.id, object,
                    mapColors)
            else
                replacement, colors, casting, launch, visualFacing, mounted, summon = captureBallReplacementFor(source.id, object.id, object)
            end
            if not replacement then return result("unsupported", "capture_object") end
            if not validColors(colors) then return result("resource_unavailable", "capture_palette") end
            local assetOK, asset = pcall(loadAsset, replacement.asset)
            if not assetOK or not asset then return result("resource_unavailable", "asset") end
            local textureOK, imageData = pcall(textureDataFor, asset, object.sprite, colors)
            if not textureOK or not imageData then return result("resource_unavailable", "texture") end
            local mountedHand
            if mounted=="FLY" or mounted=="SURF" then
                local hand=Registry.capture and Registry.capture.mounted_ball_anchor
                local definition=mounted=="FLY" and Registry.lookupFly("idle",context.mounts and context.mounts.fly,EcosystemRegistry)
                    or Registry.lookupSurfCapture("aim",0,false,"down")
                if not hand or not definition then return result("resource_unavailable","mounted_anchor") end
                local f,r=definition.flying_offset or definition.floating_offset or {},definition.rider_offset or {}
                mountedHand={x=hand.x+(f.x or 0)+(r.x or 0),y=hand.y+(f.y or 0)+(r.y or 0),
                    z=hand.z+(f.z or 0)+(r.z or 0)}
            end
            local matrix = {1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1}
            local projectileTransform
            local anchorX, anchorZ = 8, 8
            if aim then
                matrix[8] = replacement.offsetY or 0
            elseif replacement.shakeOffsetXByFrame then
                local dx = replacement.shakeOffsetXByFrame[object.frameIndex]
                if dx == nil then return result("missing_pose", "capture_frame") end
                local angle = -dx / 3.097192
                local c, s, minY = math.cos(angle), math.sin(angle), math.huge
                for _, vertex in ipairs(asset.vertices) do minY = math.min(minY, s*vertex[1]+c*vertex[2]) end
                if not finite(minY) then return result("resource_unavailable", "asset") end
                matrix = {c,-s,0,dx, s,c,0,-minY, 0,0,1,0, 0,0,0,1}
                captureOrigins[object] = nil
            else
                if type(object.sprite.getFrameGeometry) ~= "function" then return result("error", "invalid_pose") end
                local frame = object.sprite:getFrameGeometry(object.frameIndex or 0)
                if type(frame) ~= "table" or not finite(frame.width) or not finite(frame.height)
                    or not finite(frame.anchorX) or not finite(frame.anchorY) then
                    return result("error", "invalid_pose")
                end
                matrix[4] = frame.width/2-frame.anchorX
                matrix[8] = frame.anchorY-frame.height/2
                anchorZ = 12
                if not casting then
                    local player = state.player
                    local angle = yaw[visualFacing] or (player and yaw[player.facing])
                    if not angle or not finite(player.px) or not finite(player.py) then
                        return result("error", "invalid_pose")
                    end
                    local hand = summon and Registry.summon_ball_anchor or mountedHand or (Registry.capture and Registry.capture.ball_anchor) or replacement.rightHandAnchor
                    local center = captureCenter(asset)
                    local c, s = math.cos(angle), math.sin(angle)
                    -- Replace the independent native prop offset with the rotated
                    -- hand anchor in this visual matrix only; never move the object.
                    matrix[4] = player.px + 8 - object.px - anchorX + c*hand.x + s*hand.z - center[1]
                    local height = hand.y or (object.visualElevation*16 + matrix[8] + (replacement.offsetY or 0))
                    matrix[8] = height - object.visualElevation*16 - center[2]
                    matrix[12] = player.py + 8 - object.py - anchorZ - s*hand.x + c*hand.z - center[3]
                    captureOrigins[object] = nil
                else
                    local origin = captureOrigins[object]
                    if not origin or origin.view ~= state.map or origin.source ~= source
                        or origin.mapId ~= object.mapId or origin.id ~= object.id or origin.sprite ~= object.sprite then
                        origin = {x=object.px,z=object.py,view=state.map,source=source,
                            mapId=object.mapId,id=object.id,sprite=object.sprite}
                        captureOrigins[object] = origin
                    end
                    local dx, dz = object.px-origin.x, object.py-origin.z
                    local distance = math.sqrt(dx*dx+dz*dz)
                    if distance > 0 then
                        local angle = -distance/3.097192
                        local x,z = dz/distance,-dx/distance
                        local c,s = math.cos(angle),math.sin(angle)
                        local t = 1-c
                        matrix[1],matrix[2],matrix[3] = c+x*x*t,-z*s,x*z*t
                        matrix[5],matrix[6],matrix[7] = z*s,c,-x*s
                        matrix[9],matrix[10],matrix[11] = z*x*t,x*s,c+z*z*t
                    end
                    local hand = mountedHand or (Registry.capture and Registry.capture.ball_anchor)
                    if mountedHand then
                        projectileTransform={}
                        for i=1,16 do projectileTransform[i]=matrix[i] end
                    end
                    local launchAngle = yaw[visualFacing] or (type(launch)=="table" and yaw[launch.facing])
                    if hand and type(launch)=="table" and launchAngle
                        and finite(launch.startElevation) and launch.startElevation>=0
                        and finite(launch.progress) and launch.progress>=0 and launch.progress<=1 then
                        local c,s = math.cos(launchAngle),math.sin(launchAngle)
                        local center = captureCenter(asset)
                        local remaining = 1-launch.progress
                        -- Same Ball center at release as HOLD; no residual offset
                        -- at impact. Native position/elevation and roll stay intact.
                        matrix[4] = matrix[4] + remaining*(c*hand.x+s*hand.z-center[1]-matrix[4])
                        matrix[8] = matrix[8] + remaining*(hand.y-launch.startElevation*16-center[2]-matrix[8])
                        matrix[12] = matrix[12] + remaining*(8-anchorZ-s*hand.x+c*hand.z-center[3])
                    end
                end
            end
            if not geometryKeys[asset.vertices] then
                nextGeometry=nextGeometry+1; geometryKeys[asset.vertices]="g"..nextGeometry
            end
            if not textureKeys[imageData] then
                nextTexture=nextTexture+1; textureKeys[imageData]="t"..nextTexture
            end
            return {status="resolved",nativeOrigin={x=object.px,z=object.py,lift=object.visualElevation*16},
                riderAttachment=mountedHand and not casting and not summon and {
                    anchor=Registry.capture.mounted_ball_anchor,center=captureCenter(asset)} or nil,
                projectileAttachment=projectileTransform and type(launch)=="table"
                    and type(launch.startPosition)=="table" and finite(launch.startPosition.x) and finite(launch.startPosition.y)
                    and finite(launch.startElevation) and launch.startElevation>=0
                    and finite(launch.progress) and launch.progress>=0 and launch.progress<=1 and {
                    anchor=Registry.capture.mounted_ball_anchor,center=captureCenter(asset),
                    launch=launch,localTransform=projectileTransform} or nil,
                anchorOffset={x=anchorX,y=0,z=anchorZ},elements={{
                    geometry={key=geometryKeys[asset.vertices],vertices=asset.vertices,indices=asset.indices},
                    texture={key=textureKeys[imageData],imageData=imageData},localTransform=matrix}}}
        end

        local function mountedFallback(resolver,context,request)
            local ok,value=pcall(resolver,context,request)
            local selection=type(request)=='table' and request.mount
                or type(context)=='table' and type(context.mounts)=='table' and context.mounts.fly
            if selection and selection~='DEFAULT' and (not ok or value.status=='resource_unavailable'
                or value.status=='missing_pose' or value.status=='missing_model') then
                local fallback={};for k,v in pairs(context) do fallback[k]=v end
                fallback.mounts={fly='DEFAULT',surf='DEFAULT'}
                local fallbackRequest
                if request then fallbackRequest={};for k,v in pairs(request) do fallbackRequest[k]=v end;fallbackRequest.mount='DEFAULT' end
                ok,value=pcall(resolver,fallback,fallbackRequest)
            end
            if not ok then return result('error','resolution_failed') end
            return value
        end
        local mountAvailability={}
        local function mountAssetAvailable(asset)
            if mountAvailability[asset.mesh]==nil then
                local ok,value
                if type(mod.info)=='function' then ok,value=pcall(mod.info,mod,asset.mesh)
                else ok,value=pcall(loadAsset,asset) end
                mountAvailability[asset.mesh]=ok and not not value
            end
            return mountAvailability[asset.mesh]
        end
        charactersAPI = {apiVersion = 1, listMounts = function(kind)
            if retired then return {} end
            return Registry.listMounts and Registry.listMounts(kind,EcosystemRegistry,mountAssetAvailable) or {}
        end, resolveSummonAnchor = function(facing)
            if retired then return nil end
            local a, angle = Registry.summon_ball_anchor, yaw[facing]
            if not a or not angle then return nil end
            local c,s = math.cos(angle),math.sin(angle)
            return {x=c*a.x+s*a.z,y=a.y,z=-s*a.x+c*a.z}
        end, resolveRepresentation = function(request)
            if retired then return result("error", "core_retired") end
            local ok, value = pcall(resolveRepresentation, request)
            if not ok then return result("error", "resolution_failed") end
            return value
        end, resolveCapturePresentation = function(object, context)
            if retired then return result("error", "core_retired") end
            local ok, value = pcall(resolveCapturePresentation, object, context)
            if type(object) == "table" and (not ok or value.status ~= "resolved") then captureOrigins[object] = nil end
            if not ok then return result("error", "resolution_failed") end
            return value
        end, resolveCharacter = function(actor, context)
            if retired then return result("error", "core_retired") end
            local ok, value = pcall(resolve, actor, context)
            if type(actor) == "table" and (not ok or value.status ~= "resolved") then
                flightHistory[actor] = nil
            end
            if not ok then return result("error", "resolution_failed") end
            return value
        end, resolveMounted = function(context, request)
            if retired then return result("error", "core_retired") end
            return mountedFallback(resolveMounted,context,request)
        end, resolveFly = function(context)
            if retired then return result("error", "core_retired") end
            return mountedFallback(resolveFly,context)
        end}
        mod.events:once("mods.loaded", function(event)
            local owner = event.loader:resourceOwner(mod.id)
            local token = {}
            function token:release()
                retire()
                geometryKeys, textureKeys = {}, {}
                captureOrigins = setmetatable({}, {__mode = "k"})
                owner:forget(self)
            end
            local ok = owner:add(token)
            if not ok then token:release() end
        end)
        return charactersAPI
    end

    return {

        createCharactersAPI = createCharactersAPI,
        captureAimReplacementFor = captureAimReplacementFor,
        tcgReplacementFor = tcgReplacementFor,
        ecosystemReplacementFor = ecosystemReplacementFor,
        captureBallReplacementFor = captureBallReplacementFor,
        playerAppearanceReplacementFor = EcosystemRegistry.lookupPlayerAppearance,

        loadAsset =
            loadAsset,

        textureDataFor =
            textureDataFor,

        getSpritePose =
            getSpritePose
    }
end


return CharacterRuntime
