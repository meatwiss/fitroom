script_name('FitRoom')
script_author('meatwiss')
script_version('1.0')
script_url('https://www.blast.hk/threads/260497/')

local encoding = require('encoding')
encoding.default = 'CP1251'
local u8 = encoding.UTF8
local imgui_ok, imgui = pcall(require, 'mimgui')

local ROOT = getWorkingDirectory() .. '\\FitRoom'
local BASE = ROOT .. '\\base'
local config

local COLOR_SKINS = {
    [16888] = true, [16880] = true, [15638] = true, [15292] = true,
    [14013] = true, [15757] = true, [15692] = true,
}

local icons_ok, icons = pcall(function()
local ffi = require('ffi')
local imgui = require('mimgui')

local function isUtf8(str)
    if not str:find('[\128-\255]') then return true end
    local i, n = 1, #str
    while i <= n do
        local c = str:byte(i)
        if c < 0x80 then
            i = i + 1
        else
            local len = (c >= 0xC2 and c <= 0xDF) and 2
                or (c >= 0xE0 and c <= 0xEF) and 3
                or (c >= 0xF0 and c <= 0xF4) and 4 or 0
            if len == 0 or i + len - 1 > n then return false end
            for k = 1, len - 1 do
                local b = str:byte(i + k)
                if b < 0x80 or b > 0xBF then return false end
            end
            i = i + len
        end
    end
    return true
end
pcall(ffi.cdef, [[
typedef struct { int Pitch; void* pBits; } aks_lockrect;
typedef long (__stdcall *aks_fnCreateTex)(void*, unsigned int, unsigned int, unsigned int, unsigned long, unsigned int, unsigned int, void**, void*);
typedef long (__stdcall *aks_fnLock)(void*, aks_lockrect*, const void*, unsigned long);
typedef long (__stdcall *aks_fnUnlock)(void*);
typedef unsigned long (__stdcall *aks_fnRelease)(void*);
]])
local function fileExists(p)
    local f = io.open(p, 'rb')
    if f then f:close() return true end
    return false
end
local function rd16(s, i) local a, b = s:byte(i, i + 1) return a + b * 256 end
local function rd32(s, i)
    local a, b, c, d = s:byte(i, i + 3)
    return a + b * 256 + c * 65536 + d * 16777216
end
local function zipOpen(path)
    local f = io.open(path, 'rb')
    if not f then return nil, 'нет файла ' .. path end
    local size = f:seek('end')
    local tailLen = math.min(size, 65557)
    f:seek('set', size - tailLen)
    local tail = f:read(tailLen)
    local pos, from = nil, 1
    while true do
        local a = tail:find('PK\5\6', from, true)
        if not a then break end
        pos = a
        from = a + 1
    end
    if not pos then f:close() return nil, 'повреждён zip (нет оглавления)' end
    local total = rd16(tail, pos + 10)
    local cdSize = rd32(tail, pos + 12)
    local cdOff = rd32(tail, pos + 16)
    if cdOff == 0xFFFFFFFF or total == 0xFFFF then f:close() return nil, 'zip64 не поддерживается' end
    f:seek('set', cdOff)
    local cd = f:read(cdSize)
    if not cd then f:close() return nil, 'не прочитал оглавление zip' end
    local list = {}
    local p = 1
    while p + 45 <= #cd and cd:sub(p, p + 3) == 'PK\1\2' do
        local nlen = rd16(cd, p + 28)
        local elen = rd16(cd, p + 30)
        local clen = rd16(cd, p + 32)
        list[#list + 1] = {
            name = cd:sub(p + 46, p + 45 + nlen),
            method = rd16(cd, p + 10),
            csize = rd32(cd, p + 20),
            lho = rd32(cd, p + 42),
        }
        p = p + 46 + nlen + elen + clen
    end
    return { f = f, list = list }
end
local function zipDataOffset(z, ent)
    z.f:seek('set', ent.lho)
    local h = z.f:read(30)
    if not h or #h < 30 or h:sub(1, 4) ~= 'PK\3\4' then return nil end
    return ent.lho + 30 + rd16(h, 27) + rd16(h, 29)
end
local function zipRead(z, ent)
    if ent.method ~= 0 then return nil, 'файл в архиве сжат (метод ' .. ent.method .. ')' end
    local off = zipDataOffset(z, ent)
    if not off then return nil, 'повреждена запись в zip' end
    z.f:seek('set', off)
    return z.f:read(ent.csize)
end
local webp = (function()
local T_COEF0 = {
128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,
128,128,128,128,128,128,128,128,128,253,136,254,255,228,219,128,128,128,128,128,189,129,242,255,
227,213,255,219,128,128,128,106,126,227,252,214,209,255,255,128,128,128,1,98,248,255,236,226,
255,255,128,128,128,181,133,238,254,221,234,255,154,128,128,128,78,134,202,247,198,180,255,219,
128,128,128,1,185,249,255,243,255,128,128,128,128,128,184,150,247,255,236,224,128,128,128,128,
128,77,110,216,255,236,230,128,128,128,128,128,1,101,251,255,241,255,128,128,128,128,128,170,
139,241,252,236,209,255,255,128,128,128,37,116,196,243,228,255,255,255,128,128,128,1,204,254,
255,245,255,128,128,128,128,128,207,160,250,255,238,128,128,128,128,128,128,102,103,231,255,211,
171,128,128,128,128,128,1,152,252,255,240,255,128,128,128,128,128,177,135,243,255,234,225,128,
128,128,128,128,80,129,211,255,194,224,128,128,128,128,128,1,1,255,128,128,128,128,128,128,
128,128,246,1,255,128,128,128,128,128,128,128,128,255,128,128,128,128,128,128,128,128,128,128,
198,35,237,223,193,187,162,160,145,155,62,131,45,198,221,172,176,220,157,252,221,1,68,47,
146,208,149,167,221,162,255,223,128,1,149,241,255,221,224,255,255,128,128,128,184,141,234,253,
222,220,255,199,128,128,128,81,99,181,242,176,190,249,202,255,255,128,1,129,232,253,214,197,
242,196,255,255,128,99,121,210,250,201,198,255,202,128,128,128,23,91,163,242,170,187,247,210,
255,255,128,1,200,246,255,234,255,128,128,128,128,128,109,178,241,255,231,245,255,255,128,128,
128,44,130,201,253,205,192,255,255,128,128,128,1,132,239,251,219,209,255,165,128,128,128,94,
136,225,251,218,190,255,255,128,128,128,22,100,174,245,186,161,255,199,128,128,128,1,182,249,
255,232,235,128,128,128,128,128,124,143,241,255,227,234,128,128,128,128,128,35,77,181,251,193,
211,255,205,128,128,128,1,157,247,255,236,231,255,255,128,128,128,121,141,235,255,225,227,255,
255,128,128,128,45,99,188,251,195,217,255,224,128,128,128,1,1,251,255,213,255,128,128,128,
128,128,203,1,248,255,255,128,128,128,128,128,128,137,1,177,255,224,255,128,128,128,128,128,
253,9,248,251,207,208,255,192,128,128,128,175,13,224,243,193,185,249,198,255,255,128,73,17,
171,221,161,179,236,167,255,234,128,1,95,247,253,212,183,255,255,128,128,128,239,90,244,250,
211,209,255,255,128,128,128,155,77,195,248,188,195,255,255,128,128,128,1,24,239,251,218,219,
255,205,128,128,128,201,51,219,255,196,186,128,128,128,128,128,69,46,190,239,201,218,255,228,
128,128,128,1,191,251,255,255,128,128,128,128,128,128,223,165,249,255,213,255,128,128,128,128,
128,141,124,248,255,255,128,128,128,128,128,128,1,16,248,255,255,128,128,128,128,128,128,190,
36,230,255,236,255,128,128,128,128,128,149,1,255,128,128,128,128,128,128,128,128,1,226,255,
128,128,128,128,128,128,128,128,247,192,255,128,128,128,128,128,128,128,128,240,128,255,128,128,
128,128,128,128,128,128,1,134,252,255,255,128,128,128,128,128,128,213,62,250,255,255,128,128,
128,128,128,128,55,93,255,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,
128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,
202,24,213,235,186,191,220,160,240,175,255,126,38,182,232,169,184,228,174,255,187,128,61,46,
138,219,151,178,240,170,255,216,128,1,112,230,250,199,191,247,159,255,255,128,166,109,228,252,
211,215,255,174,128,128,128,39,77,162,232,172,180,245,178,255,255,128,1,52,220,246,198,199,
249,220,255,255,128,124,74,191,243,183,193,250,221,255,255,128,24,71,130,219,154,170,243,182,
255,255,128,1,182,225,249,219,240,255,224,128,128,128,149,150,226,252,216,205,255,171,128,128,
128,28,108,170,242,183,194,254,223,255,255,128,1,81,230,252,204,203,255,192,128,128,128,123,
102,209,247,188,196,255,233,128,128,128,20,95,153,243,164,173,255,203,128,128,128,1,222,248,
255,216,213,128,128,128,128,128,168,175,246,252,235,205,255,255,128,128,128,47,116,215,255,211,
212,255,255,128,128,128,1,121,236,253,212,214,255,255,128,128,128,141,84,213,252,201,202,255,
219,128,128,128,42,80,160,240,162,185,255,205,128,128,128,1,1,255,128,128,128,128,128,128,
128,128,244,1,255,128,128,128,128,128,128,128,128,238,1,255,128,128,128,128,128,128,128,128
}
local T_UPD = {
255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
255,255,255,255,255,255,255,255,255,176,246,255,255,255,255,255,255,255,255,255,223,241,252,255,
255,255,255,255,255,255,255,249,253,253,255,255,255,255,255,255,255,255,255,244,252,255,255,255,
255,255,255,255,255,234,254,254,255,255,255,255,255,255,255,255,253,255,255,255,255,255,255,255,
255,255,255,255,246,254,255,255,255,255,255,255,255,255,239,253,254,255,255,255,255,255,255,255,
255,254,255,254,255,255,255,255,255,255,255,255,255,248,254,255,255,255,255,255,255,255,255,251,
255,254,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,253,254,
255,255,255,255,255,255,255,255,251,254,254,255,255,255,255,255,255,255,255,254,255,254,255,255,
255,255,255,255,255,255,255,254,253,255,254,255,255,255,255,255,255,250,255,254,255,254,255,255,
255,255,255,255,254,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
217,255,255,255,255,255,255,255,255,255,255,225,252,241,253,255,255,254,255,255,255,255,234,250,
241,250,253,255,253,254,255,255,255,255,254,255,255,255,255,255,255,255,255,255,223,254,254,255,
255,255,255,255,255,255,255,238,253,254,254,255,255,255,255,255,255,255,255,248,254,255,255,255,
255,255,255,255,255,249,254,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
255,255,255,255,253,255,255,255,255,255,255,255,255,255,247,254,255,255,255,255,255,255,255,255,
255,255,255,255,255,255,255,255,255,255,255,255,255,253,254,255,255,255,255,255,255,255,255,252,
255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,254,254,
255,255,255,255,255,255,255,255,253,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
255,255,255,255,255,255,255,254,253,255,255,255,255,255,255,255,255,250,255,255,255,255,255,255,
255,255,255,255,254,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
186,251,250,255,255,255,255,255,255,255,255,234,251,244,254,255,255,255,255,255,255,255,251,251,
243,253,254,255,254,255,255,255,255,255,253,254,255,255,255,255,255,255,255,255,236,253,254,255,
255,255,255,255,255,255,255,251,253,253,254,254,255,255,255,255,255,255,255,254,254,255,255,255,
255,255,255,255,255,254,254,254,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
255,255,255,255,254,255,255,255,255,255,255,255,255,255,254,254,255,255,255,255,255,255,255,255,
255,254,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,254,
255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
248,255,255,255,255,255,255,255,255,255,255,250,254,252,254,255,255,255,255,255,255,255,248,254,
249,253,255,255,255,255,255,255,255,255,253,253,255,255,255,255,255,255,255,255,246,253,253,255,
255,255,255,255,255,255,255,252,254,251,254,254,255,255,255,255,255,255,255,254,252,255,255,255,
255,255,255,255,255,248,254,253,255,255,255,255,255,255,255,255,253,255,254,254,255,255,255,255,
255,255,255,255,251,254,255,255,255,255,255,255,255,255,245,251,254,255,255,255,255,255,255,255,
255,253,253,254,255,255,255,255,255,255,255,255,255,251,253,255,255,255,255,255,255,255,255,252,
253,254,255,255,255,255,255,255,255,255,255,254,255,255,255,255,255,255,255,255,255,255,252,255,
255,255,255,255,255,255,255,255,249,255,254,255,255,255,255,255,255,255,255,255,255,254,255,255,
255,255,255,255,255,255,255,255,253,255,255,255,255,255,255,255,255,250,255,255,255,255,255,255,
255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,
255,255,254,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
}
local T_BMODES = {
231,120,48,89,115,113,120,152,112,152,179,64,126,170,118,46,70,95,175,69,143,80,85,82,
72,155,103,56,58,10,171,218,189,17,13,152,114,26,17,163,44,195,21,10,173,121,24,80,
195,26,62,44,64,85,144,71,10,38,171,213,144,34,26,170,46,55,19,136,160,33,206,71,
63,20,8,114,114,208,12,9,226,81,40,11,96,182,84,29,16,36,134,183,89,137,98,101,
106,165,148,72,187,100,130,157,111,32,75,80,66,102,167,99,74,62,40,234,128,41,53,9,
178,241,141,26,8,107,74,43,26,146,73,166,49,23,157,65,38,105,160,51,52,31,115,128,
104,79,12,27,217,255,87,17,7,87,68,71,44,114,51,15,186,23,47,41,14,110,182,183,
21,17,194,66,45,25,102,197,189,23,18,22,88,88,147,150,42,46,45,196,205,43,97,183,
117,85,38,35,179,61,39,53,200,87,26,21,43,232,171,56,34,51,104,114,102,29,93,77,
39,28,85,171,58,165,90,98,64,34,22,116,206,23,34,43,166,73,107,54,32,26,51,1,
81,43,31,68,25,106,22,64,171,36,225,114,34,19,21,102,132,188,16,76,124,62,18,78,
95,85,57,50,48,51,193,101,35,159,215,111,89,46,111,60,148,31,172,219,228,21,18,111,
112,113,77,85,179,255,38,120,114,40,42,1,196,245,209,10,25,109,88,43,29,140,166,213,
37,43,154,61,63,30,155,67,45,68,1,209,100,80,8,43,154,1,51,26,71,142,78,78,
16,255,128,34,197,171,41,40,5,102,211,183,4,1,221,51,50,17,168,209,192,23,25,82,
138,31,36,171,27,166,38,44,229,67,87,58,169,82,115,26,59,179,63,59,90,180,59,166,
93,73,154,40,40,21,116,143,209,34,39,175,47,15,16,183,34,223,49,45,183,46,17,33,
183,6,98,15,32,183,57,46,22,24,128,1,54,17,37,65,32,73,115,28,128,23,128,205,
40,3,9,115,51,192,18,6,223,87,37,9,115,59,77,64,21,47,104,55,44,218,9,54,
53,130,226,64,90,70,205,40,41,23,26,57,54,57,112,184,5,41,38,166,213,30,34,26,
133,152,116,10,32,134,39,19,53,221,26,114,32,73,255,31,9,65,234,2,15,1,118,73,
75,32,12,51,192,255,160,43,51,88,31,35,67,102,85,55,186,85,56,21,23,111,59,205,
45,37,192,55,38,70,124,73,102,1,34,98,125,98,42,88,104,85,117,175,82,95,84,53,
89,128,100,113,101,45,75,79,123,47,51,128,81,171,1,57,17,5,71,102,57,53,41,49,
38,33,13,121,57,73,26,1,85,41,10,67,138,77,110,90,47,114,115,21,2,10,102,255,
166,23,6,101,29,16,10,85,128,101,196,26,57,18,10,102,102,213,34,20,43,117,20,15,
36,163,128,68,1,26,102,61,71,37,34,53,31,243,192,69,60,71,38,73,119,28,222,37,
68,45,128,34,1,47,11,245,171,62,17,19,70,146,85,55,62,70,37,43,37,154,100,163,
85,160,1,63,9,92,136,28,64,32,201,85,75,15,9,9,64,255,184,119,16,86,6,28,
5,64,255,25,248,1,56,8,17,132,137,255,55,116,128,58,15,20,82,135,57,26,121,40,
164,50,31,137,154,133,25,35,218,51,103,44,131,131,123,31,6,158,86,40,64,135,148,224,
45,183,128,22,26,17,131,240,154,14,1,209,45,16,21,91,64,222,7,1,197,56,21,39,
155,60,138,23,102,213,83,12,13,54,192,255,68,47,28,85,26,85,85,128,128,32,146,171,
18,11,7,63,144,171,4,4,246,35,27,10,146,174,171,12,26,128,190,80,35,99,180,80,
126,54,45,85,126,47,87,176,51,41,20,32,101,75,128,139,118,146,116,128,85,56,41,15,
176,236,85,37,9,62,71,30,17,119,118,255,17,18,138,101,38,60,138,55,70,43,26,142,
146,36,19,30,171,255,97,27,20,138,45,61,62,219,1,81,188,64,32,41,20,117,151,142,
20,21,163,112,19,12,61,195,128,48,4,24
}
local T_DC = {
4,5,6,7,8,9,10,10,11,12,13,14,15,16,17,17,18,19,20,20,21,21,22,22,
23,23,24,25,25,26,27,28,29,30,31,32,33,34,35,36,37,37,38,39,40,41,42,43,
44,45,46,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,64,65,66,
67,68,69,70,71,72,73,74,75,76,76,77,78,79,80,81,82,83,84,85,86,87,88,89,
91,93,95,96,98,100,101,102,104,106,108,110,112,114,116,118,122,124,126,128,130,132,134,136,
138,140,143,145,148,151,154,157
}
local T_AC = {
4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,
28,29,30,31,32,33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,48,49,50,51,
52,53,54,55,56,57,58,60,62,64,66,68,70,72,74,76,78,80,82,84,86,88,90,92,
94,96,98,100,102,104,106,108,110,112,114,116,119,122,125,128,131,134,137,140,143,146,149,152,
155,158,161,164,167,170,173,177,181,185,189,193,197,201,205,209,213,217,221,225,229,234,239,245,
249,254,259,264,269,274,279,284
}
local T_C2P = {
24,7,23,25,40,6,39,41,22,26,38,42,56,5,55,57,21,27,54,58,37,43,72,4,
71,73,20,28,53,59,70,74,36,44,88,69,75,52,60,3,87,89,19,29,86,90,35,45,
68,76,85,91,51,61,104,2,103,105,18,30,102,106,34,46,84,92,67,77,101,107,50,62,
120,1,119,121,83,93,17,31,100,108,66,78,118,122,33,47,117,123,49,63,99,109,82,94,
0,116,124,65,79,16,32,98,110,48,115,125,81,95,64,114,126,97,111,80,113,127,96,112
}
local bit = require 'bit'
local band, bor, bxor, lshift, rshift = bit.band, bit.bor, bit.bxor, bit.lshift, bit.rshift
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local sbyte = string.byte
local function u16(s, i) local a, b = sbyte(s, i, i + 1) return a + b * 256 end
local function u24(s, i) local a, b, c = sbyte(s, i, i + 2) return a + b * 256 + c * 65536 end
local function u32(s, i) local a, b, c, d = sbyte(s, i, i + 3) return a + b * 256 + c * 65536 + d * 16777216 end
local function clip(v) if v < 0 then return 0 elseif v > 255 then return 255 end return v end
local BANDS = { 0, 1, 2, 3, 6, 4, 5, 6, 6, 6, 6, 6, 6, 6, 6, 7, 0 }
local ZIGZAG = { 0, 1, 4, 8, 5, 2, 3, 6, 9, 12, 13, 10, 7, 11, 14, 15 }
local CATS = { { 173, 148, 140 }, { 176, 155, 140, 135 }, { 180, 157, 141, 134, 130 },
    { 254, 254, 243, 230, 196, 177, 153, 140, 133, 130, 129 } }
local KY4 = { 0, 1, -1, 2, -2, 3, 4, 6, -3, 5, -4, -5, -6, 7, -7, 8, -8, -9 }
local function newBD(s, pos, size)
    local b0, b1 = sbyte(s, pos, pos + 1)
    return { s = s, p = pos + 2, e = pos + size, value = (b0 or 0) * 256 + (b1 or 0), range = 255, bits = 0 }
end
local function getBit(bd, prob)
    local range = bd.range
    local split = 1 + floor(((range - 1) * prob) / 256)
    local SPLIT = split * 256
    local v
    local value = bd.value
    if value >= SPLIT then
        v = 1
        range = range - split
        value = value - SPLIT
    else
        v = 0
        range = split
    end
    while range < 128 do
        value = value * 2
        range = range * 2
        local nb = bd.bits + 1
        if nb == 8 then
            nb = 0
            local p = bd.p
            if p < bd.e then value = value + sbyte(bd.s, p) end
            bd.p = p + 1
        end
        bd.bits = nb
    end
    bd.range = range
    bd.value = value
    return v
end
local function getValue(bd, n)
    local v = 0
    for _ = 1, n do v = v * 2 + getBit(bd, 128) end
    return v
end
local function getSigned(bd, n)
    local v = getValue(bd, n)
    if getBit(bd, 128) == 1 then return -v end
    return v
end
local function getLarge(bd, probs, base)
    local v
    if getBit(bd, probs[base + 4]) == 0 then
        if getBit(bd, probs[base + 5]) == 0 then v = 2 else v = 3 + getBit(bd, probs[base + 6]) end
    else
        if getBit(bd, probs[base + 7]) == 0 then
            if getBit(bd, probs[base + 8]) == 0 then
                v = 5 + getBit(bd, 159)
            else
                v = 7 + 2 * getBit(bd, 165)
                v = v + getBit(bd, 145)
            end
        else
            local bit1 = getBit(bd, probs[base + 9])
            local bit0 = getBit(bd, probs[base + 10 + bit1])
            local cat = 2 * bit1 + bit0
            local tab = CATS[cat + 1]
            v = 0
            for i = 1, #tab do v = v + v + getBit(bd, tab[i]) end
            v = v + 3 + 8 * (2 ^ cat)
        end
    end
    return v
end
local function getCoeffs(bd, probs, t, ctx, dcq, acq, n, out, ob)
    local base = (t * 8 + BANDS[n + 1]) * 33 + ctx * 11
    while n < 16 do
        if getBit(bd, probs[base + 1]) == 0 then return n end
        while getBit(bd, probs[base + 2]) == 0 do
            n = n + 1
            if n == 16 then return 16 end
            base = (t * 8 + BANDS[n + 1]) * 33
        end
        local nbase = (t * 8 + BANDS[n + 2]) * 33
        local v
        if getBit(bd, probs[base + 3]) == 0 then
            v = 1
            base = nbase + 11
        else
            v = getLarge(bd, probs, base)
            base = nbase + 22
        end
        if getBit(bd, 128) == 1 then v = -v end
        out[ob + ZIGZAG[n + 1] + 1] = v * (n > 0 and acq or dcq)
        n = n + 1
    end
    return 16
end
local function wht(inp, out)
    local tmp = {}
    for i = 0, 3 do
        local a0 = inp[1 + i] + inp[13 + i]
        local a1 = inp[5 + i] + inp[9 + i]
        local a2 = inp[5 + i] - inp[9 + i]
        local a3 = inp[1 + i] - inp[13 + i]
        tmp[1 + i] = a0 + a1
        tmp[9 + i] = a0 - a1
        tmp[5 + i] = a3 + a2
        tmp[13 + i] = a3 - a2
    end
    for i = 0, 3 do
        local dc = tmp[1 + i * 4] + 3
        local a0 = dc + tmp[4 + i * 4]
        local a1 = tmp[2 + i * 4] + tmp[3 + i * 4]
        local a2 = tmp[2 + i * 4] - tmp[3 + i * 4]
        local a3 = dc - tmp[4 + i * 4]
        out[(i * 4 + 0) * 16 + 1] = floor((a0 + a1) / 8)
        out[(i * 4 + 1) * 16 + 1] = floor((a3 + a2) / 8)
        out[(i * 4 + 2) * 16 + 1] = floor((a0 - a1) / 8)
        out[(i * 4 + 3) * 16 + 1] = floor((a3 - a2) / 8)
    end
end
local function mul1(a) return floor(a * 20091 / 65536) + a end
local function mul2(a) return floor(a * 35468 / 65536) end
local function idctAdd(coef, co, W, S, px, py)
    local tmp = {}
    for i = 0, 3 do
        local i0, i4, i8, i12 = coef[co + 1 + i], coef[co + 5 + i], coef[co + 9 + i], coef[co + 13 + i]
        local a, b = i0 + i8, i0 - i8
        local c = mul2(i4) - mul1(i12)
        local d = mul1(i4) + mul2(i12)
        tmp[4 * i + 1] = a + d
        tmp[4 * i + 2] = b + c
        tmp[4 * i + 3] = b - c
        tmp[4 * i + 4] = a - d
    end
    for i = 0, 3 do
        local dc = tmp[i + 1] + 4
        local a, b = dc + tmp[i + 9], dc - tmp[i + 9]
        local c = mul2(tmp[i + 5]) - mul1(tmp[i + 13])
        local d = mul1(tmp[i + 5]) + mul2(tmp[i + 13])
        local base = (py + i + 1) * S + px + 2
        W[base] = clip(W[base] + floor((a + d) / 8))
        W[base + 1] = clip(W[base + 1] + floor((b + c) / 8))
        W[base + 2] = clip(W[base + 2] + floor((b - c) / 8))
        W[base + 3] = clip(W[base + 3] + floor((a - d) / 8))
    end
end
local function wi(S, px, py) return (py + 1) * S + px + 2 end
local function predBig(W, S, N, mode, mbx, mby)
    if mode == 0 then
        local sum, dc = 0, 128
        if mby > 0 and mbx > 0 then
            for i = 0, N - 1 do sum = sum + W[wi(S, i, -1)] + W[wi(S, -1, i)] end
            dc = floor((sum + N) / (2 * N))
        elseif mby > 0 then
            for i = 0, N - 1 do sum = sum + W[wi(S, i, -1)] end
            dc = floor((sum + N / 2) / N)
        elseif mbx > 0 then
            for i = 0, N - 1 do sum = sum + W[wi(S, -1, i)] end
            dc = floor((sum + N / 2) / N)
        end
        for y = 0, N - 1 do for x = 0, N - 1 do W[wi(S, x, y)] = dc end end
    elseif mode == 1 then
        local corner = W[wi(S, -1, -1)]
        for y = 0, N - 1 do
            local l = W[wi(S, -1, y)] - corner
            for x = 0, N - 1 do W[wi(S, x, y)] = clip(l + W[wi(S, x, -1)]) end
        end
    elseif mode == 2 then
        for y = 0, N - 1 do for x = 0, N - 1 do W[wi(S, x, y)] = W[wi(S, x, -1)] end end
    else
        for y = 0, N - 1 do
            local l = W[wi(S, -1, y)]
            for x = 0, N - 1 do W[wi(S, x, y)] = l end
        end
    end
end
local function avg3(a, b, c) return floor((a + 2 * b + c + 2) / 4) end
local function avg2(a, b) return floor((a + b + 1) / 2) end
local function pred4(W, S, px, py, mode)
    local base = (py + 1) * S + px + 2
    local top = base - S
    local A, B, C, D, E, F, G, H = W[top], W[top + 1], W[top + 2], W[top + 3], W[top + 4], W[top + 5], W[top + 6], W[top + 7]
    local I, J, K, L = W[base - 1], W[base + S - 1], W[base + 2 * S - 1], W[base + 3 * S - 1]
    local X = W[top - 1]
    local o = {}
    local function d(x, y, v) o[y * 4 + x + 1] = v end
    if mode == 0 then
        local dc = floor((A + B + C + D + I + J + K + L + 4) / 8)
        for i = 1, 16 do o[i] = dc end
    elseif mode == 1 then
        local ls = { I, J, K, L }
        local ts = { A, B, C, D }
        for y = 0, 3 do for x = 0, 3 do d(x, y, clip(ls[y + 1] + ts[x + 1] - X)) end end
    elseif mode == 2 then
        local v = { avg3(X, A, B), avg3(A, B, C), avg3(B, C, D), avg3(C, D, E) }
        for y = 0, 3 do for x = 0, 3 do d(x, y, v[x + 1]) end end
    elseif mode == 3 then
        local v = { avg3(X, I, J), avg3(I, J, K), avg3(J, K, L), avg3(K, L, L) }
        for y = 0, 3 do for x = 0, 3 do d(x, y, v[y + 1]) end end
    elseif mode == 4 then
        d(0, 3, avg3(J, K, L))
        local v = avg3(I, J, K); d(1, 3, v); d(0, 2, v)
        v = avg3(X, I, J); d(2, 3, v); d(1, 2, v); d(0, 1, v)
        v = avg3(A, X, I); d(3, 3, v); d(2, 2, v); d(1, 1, v); d(0, 0, v)
        v = avg3(B, A, X); d(3, 2, v); d(2, 1, v); d(1, 0, v)
        v = avg3(C, B, A); d(3, 1, v); d(2, 0, v)
        d(3, 0, avg3(D, C, B))
    elseif mode == 5 then
        local v = avg2(X, A); d(0, 0, v); d(1, 2, v)
        v = avg2(A, B); d(1, 0, v); d(2, 2, v)
        v = avg2(B, C); d(2, 0, v); d(3, 2, v)
        d(3, 0, avg2(C, D))
        d(0, 3, avg3(K, J, I))
        d(0, 2, avg3(J, I, X))
        v = avg3(I, X, A); d(0, 1, v); d(1, 3, v)
        v = avg3(X, A, B); d(1, 1, v); d(2, 3, v)
        v = avg3(A, B, C); d(2, 1, v); d(3, 3, v)
        d(3, 1, avg3(B, C, D))
    elseif mode == 6 then
        d(0, 0, avg3(A, B, C))
        local v = avg3(B, C, D); d(1, 0, v); d(0, 1, v)
        v = avg3(C, D, E); d(2, 0, v); d(1, 1, v); d(0, 2, v)
        v = avg3(D, E, F); d(3, 0, v); d(2, 1, v); d(1, 2, v); d(0, 3, v)
        v = avg3(E, F, G); d(3, 1, v); d(2, 2, v); d(1, 3, v)
        v = avg3(F, G, H); d(3, 2, v); d(2, 3, v)
        d(3, 3, avg3(G, H, H))
    elseif mode == 7 then
        d(0, 0, avg2(A, B))
        local v = avg2(B, C); d(1, 0, v); d(0, 2, v)
        v = avg2(C, D); d(2, 0, v); d(1, 2, v)
        v = avg2(D, E); d(3, 0, v); d(2, 2, v)
        d(0, 1, avg3(A, B, C))
        v = avg3(B, C, D); d(1, 1, v); d(0, 3, v)
        v = avg3(C, D, E); d(2, 1, v); d(1, 3, v)
        v = avg3(D, E, F); d(3, 1, v); d(2, 3, v)
        d(3, 2, avg3(E, F, G))
        d(3, 3, avg3(F, G, H))
    elseif mode == 8 then
        local v = avg2(I, X); d(0, 0, v); d(2, 1, v)
        v = avg2(J, I); d(0, 1, v); d(2, 2, v)
        v = avg2(K, J); d(0, 2, v); d(2, 3, v)
        d(0, 3, avg2(L, K))
        d(3, 0, avg3(A, B, C))
        d(2, 0, avg3(X, A, B))
        v = avg3(I, X, A); d(1, 0, v); d(3, 1, v)
        v = avg3(J, I, X); d(1, 1, v); d(3, 2, v)
        v = avg3(K, J, I); d(1, 2, v); d(3, 3, v)
        d(1, 3, avg3(L, K, J))
    else
        d(0, 0, avg2(I, J))
        local v = avg2(J, K); d(2, 0, v); d(0, 1, v)
        v = avg2(K, L); d(2, 1, v); d(0, 2, v)
        d(1, 0, avg3(I, J, K))
        v = avg3(J, K, L); d(3, 0, v); d(1, 1, v)
        v = avg3(K, L, L); d(3, 1, v); d(1, 2, v)
        d(3, 2, L); d(2, 2, L); d(0, 3, L); d(1, 3, L); d(2, 3, L); d(3, 3, L)
    end
    for y = 0, 3 do
        for x = 0, 3 do W[base + y * S + x] = o[y * 4 + x + 1] end
    end
end
local function sclip1(v) if v < -128 then return -128 elseif v > 127 then return 127 end return v end
local function sclip2(v) if v < -16 then return -16 elseif v > 15 then return 15 end return v end
local function doFilter2(P, p, st)
    local p1, p0, q0, q1 = P[p - 2 * st], P[p - st], P[p], P[p + st]
    local a = 3 * (q0 - p0) + sclip1(p1 - q1)
    local a1 = sclip2(floor((a + 4) / 8))
    local a2 = sclip2(floor((a + 3) / 8))
    P[p - st] = clip(p0 + a2)
    P[p] = clip(q0 - a1)
end
local function doFilter4(P, p, st)
    local p1, p0, q0, q1 = P[p - 2 * st], P[p - st], P[p], P[p + st]
    local a = 3 * (q0 - p0)
    local a1 = sclip2(floor((a + 4) / 8))
    local a2 = sclip2(floor((a + 3) / 8))
    local a3 = floor((a1 + 1) / 2)
    P[p - 2 * st] = clip(p1 + a3)
    P[p - st] = clip(p0 + a2)
    P[p] = clip(q0 - a1)
    P[p + st] = clip(q1 - a3)
end
local function doFilter6(P, p, st)
    local p2, p1, p0 = P[p - 3 * st], P[p - 2 * st], P[p - st]
    local q0, q1, q2 = P[p], P[p + st], P[p + 2 * st]
    local a = sclip1(3 * (q0 - p0) + sclip1(p1 - q1))
    local a1 = floor((27 * a + 63) / 128)
    local a2 = floor((18 * a + 63) / 128)
    local a3 = floor((9 * a + 63) / 128)
    P[p - 3 * st] = clip(p2 + a3)
    P[p - 2 * st] = clip(p1 + a2)
    P[p - st] = clip(p0 + a1)
    P[p] = clip(q0 - a1)
    P[p + st] = clip(q1 - a2)
    P[p + 2 * st] = clip(q2 - a3)
end
local function hev(P, p, st, th)
    return abs(P[p - 2 * st] - P[p - st]) > th or abs(P[p + st] - P[p]) > th
end
local function needs1(P, p, st, t)
    return 4 * abs(P[p - st] - P[p]) + abs(P[p - 2 * st] - P[p + st]) <= t
end
local function loop26(P, p, hs, vs, size, thresh, ith, hth)
    local t2 = 2 * thresh + 1
    local lo, hi = -ith, ith
    local h2, h3, h4 = hs * 2, hs * 3, hs * 4
    for _ = 1, size do
        local p3, p2, p1, p0 = P[p - h4], P[p - h3], P[p - h2], P[p - hs]
        local q0, q1, q2, q3 = P[p], P[p + hs], P[p + h2], P[p + h3]
        local d = p0 - q0
        if d < 0 then d = -d end
        local remain = t2 - 4 * d
        if remain >= 0 then
            d = p1 - q1
            if d >= -remain and d <= remain then
                d = p3 - p2
                if d >= lo and d <= hi then
                    d = p2 - p1
                    if d >= lo and d <= hi then
                        d = p1 - p0
                        if d >= lo and d <= hi then
                            d = q3 - q2
                            if d >= lo and d <= hi then
                                d = q2 - q1
                                if d >= lo and d <= hi then
                                    d = q1 - q0
                                    if d >= lo and d <= hi then
                                        local e = p1 - p0
                                        if e < 0 then e = -e end
                                        local f = q1 - q0
                                        if f < 0 then f = -f end
                                        if e > hth or f > hth then doFilter2(P, p, hs)
                                        else doFilter6(P, p, hs) end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        p = p + vs
    end
end
local function loop24(P, p, hs, vs, size, thresh, ith, hth)
    local t2 = 2 * thresh + 1
    local lo, hi = -ith, ith
    local h2, h3, h4 = hs * 2, hs * 3, hs * 4
    for _ = 1, size do
        local p3, p2, p1, p0 = P[p - h4], P[p - h3], P[p - h2], P[p - hs]
        local q0, q1, q2, q3 = P[p], P[p + hs], P[p + h2], P[p + h3]
        local d = p0 - q0
        if d < 0 then d = -d end
        local remain = t2 - 4 * d
        if remain >= 0 then
            d = p1 - q1
            if d >= -remain and d <= remain then
                d = p3 - p2
                if d >= lo and d <= hi then
                    d = p2 - p1
                    if d >= lo and d <= hi then
                        d = p1 - p0
                        if d >= lo and d <= hi then
                            d = q3 - q2
                            if d >= lo and d <= hi then
                                d = q2 - q1
                                if d >= lo and d <= hi then
                                    d = q1 - q0
                                    if d >= lo and d <= hi then
                                        local e = p1 - p0
                                        if e < 0 then e = -e end
                                        local f = q1 - q0
                                        if f < 0 then f = -f end
                                        if e > hth or f > hth then doFilter2(P, p, hs)
                                        else doFilter4(P, p, hs) end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        p = p + vs
    end
end
local function simpleLoop(P, p, hs, vs, thresh)
    local t2 = 2 * thresh + 1
    for _ = 1, 16 do
        if needs1(P, p, hs, t2) then doFilter2(P, p, hs) end
        p = p + vs
    end
end
local function dqIdx(q, mx) if q < 0 then return 0 elseif q > mx then return mx end return q end
local function decodeVP8Planes(s, pos, size)
    local b0, b1, b2 = sbyte(s, pos, pos + 2)
    local tag = b0 + b1 * 256 + b2 * 65536
    if tag % 2 ~= 0 then error('VP8: не ключевой кадр') end
    local firstSize = floor(tag / 32)
    local c0, c1, c2 = sbyte(s, pos + 3, pos + 5)
    if c0 ~= 0x9d or c1 ~= 0x01 or c2 ~= 0x2a then error('VP8: нет стартового кода') end
    local w = u16(s, pos + 6) % 16384
    local h = u16(s, pos + 8) % 16384
    local bd = newBD(s, pos + 10, firstSize)
    local mbw, mbh = floor((w + 15) / 16), floor((h + 15) / 16)
    getValue(bd, 1)
    getValue(bd, 1)
    local useSeg, updateMap, absDelta = getValue(bd, 1), 0, 0
    local segQ, segF, segP = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 255, 255, 255 }
    if useSeg == 1 then
        updateMap = getValue(bd, 1)
        if getValue(bd, 1) == 1 then
            absDelta = getValue(bd, 1)
            for i = 1, 4 do segQ[i] = (getValue(bd, 1) == 1) and getSigned(bd, 7) or 0 end
            for i = 1, 4 do segF[i] = (getValue(bd, 1) == 1) and getSigned(bd, 6) or 0 end
        end
        if updateMap == 1 then
            for i = 1, 3 do segP[i] = (getValue(bd, 1) == 1) and getValue(bd, 8) or 255 end
        end
    end
    local simple = getValue(bd, 1)
    local level = getValue(bd, 6)
    local sharp = getValue(bd, 3)
    local useDelta = getValue(bd, 1)
    local refD, modeD = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
    if useDelta == 1 then
        if getValue(bd, 1) == 1 then
            for i = 1, 4 do if getValue(bd, 1) == 1 then refD[i] = getSigned(bd, 6) end end
            for i = 1, 4 do if getValue(bd, 1) == 1 then modeD[i] = getSigned(bd, 6) end end
        end
    end
    local filterType = (level == 0) and 0 or (simple == 1 and 1 or 2)
    local nparts = 2 ^ getValue(bd, 2)
    local partsStart = pos + 10 + firstSize
    local dataPos = partsStart + 3 * (nparts - 1)
    local endPos = pos + size
    local tbds = {}
    for i = 1, nparts do
        local psz
        if i < nparts then psz = u24(s, partsStart + 3 * (i - 1)) else psz = endPos - dataPos end
        if psz < 0 then psz = 0 end
        tbds[i] = newBD(s, dataPos, psz)
        dataPos = dataPos + psz
    end
    local baseQ = getValue(bd, 7)
    local function dq() if getValue(bd, 1) == 1 then return getSigned(bd, 4) end return 0 end
    local dqy1dc, dqy2dc, dqy2ac, dquvdc, dquvac = dq(), dq(), dq(), dq(), dq()
    local dqm = {}
    for i = 1, 4 do
        local q
        if useSeg == 1 then
            q = segQ[i]
            if absDelta == 0 then q = q + baseQ end
        else
            q = baseQ
        end
        local m = {}
        m.y1dc = T_DC[dqIdx(q + dqy1dc, 127) + 1]
        m.y1ac = T_AC[dqIdx(q, 127) + 1]
        m.y2dc = T_DC[dqIdx(q + dqy2dc, 127) + 1] * 2
        m.y2ac = floor(T_AC[dqIdx(q + dqy2ac, 127) + 1] * 101581 / 65536)
        if m.y2ac < 8 then m.y2ac = 8 end
        m.uvdc = T_DC[dqIdx(q + dquvdc, 117) + 1]
        m.uvac = T_AC[dqIdx(q + dquvac, 127) + 1]
        dqm[i] = m
    end
    getValue(bd, 1)
    local probs = {}
    for i = 1, 1056 do
        if getBit(bd, T_UPD[i]) == 1 then probs[i] = getValue(bd, 8) else probs[i] = T_COEF0[i] end
    end
    local useSkip, skipP = getValue(bd, 1), 0
    if useSkip == 1 then skipP = getValue(bd, 8) end
    local fstr = {}
    if filterType > 0 then
        for sgi = 1, 4 do
            fstr[sgi] = {}
            local baseLevel
            if useSeg == 1 then
                baseLevel = segF[sgi]
                if absDelta == 0 then baseLevel = baseLevel + level end
            else
                baseLevel = level
            end
            for i4 = 0, 1 do
                local lv = baseLevel
                if useDelta == 1 then
                    lv = lv + refD[1]
                    if i4 == 1 then lv = lv + modeD[1] end
                end
                if lv < 0 then lv = 0 elseif lv > 63 then lv = 63 end
                local info = { limit = 0, inner = i4 }
                if lv > 0 then
                    local il = lv
                    if sharp > 0 then
                        if sharp > 4 then il = floor(il / 4) else il = floor(il / 2) end
                        if il > 9 - sharp then il = 9 - sharp end
                    end
                    if il < 1 then il = 1 end
                    info.ilevel = il
                    info.limit = 2 * lv + il
                    info.hth = (lv >= 40) and 2 or ((lv >= 15) and 1 or 0)
                end
                fstr[sgi][i4 + 1] = info
            end
        end
    end
    local ys, uvs = mbw * 16, mbw * 8
    local Y = ffi.new('uint8_t[?]', ys * mbh * 16 + 1)
    local chromaSize = uvs * mbh * 8 + 1
    local U, V = ffi.new('uint8_t[?]', chromaSize), ffi.new('uint8_t[?]', chromaSize)
    local topNz, topModes = {}, {}
    for i = 1, mbw do topNz[i] = { 0, 0, 0, 0, 0, 0, 0, 0, 0 } end
    for i = 1, 4 * mbw do topModes[i] = 0 end
    local finfo = {}
    local coeffs, y2 = {}, {}
    local WY, WU, WV = {}, {}, {}
    local SY, SU = 21, 9
    for mby = 0, mbh - 1 do
        local tbd = tbds[(mby % nparts) + 1]
        local leftNz = { 0, 0, 0, 0, 0, 0, 0, 0, 0 }
        local leftModes = { 0, 0, 0, 0 }
        for mbx = 0, mbw - 1 do
            local seg = 0
            if updateMap == 1 then
                if getBit(bd, segP[1]) == 0 then seg = getBit(bd, segP[2]) else seg = getBit(bd, segP[3]) + 2 end
            end
            local skip = 0
            if useSkip == 1 then skip = getBit(bd, skipP) end
            local isI4 = (getBit(bd, 145) == 0)
            local ymode
            local imodes = {}
            if not isI4 then
                if getBit(bd, 156) == 1 then
                    if getBit(bd, 128) == 1 then ymode = 1 else ymode = 3 end
                else
                    if getBit(bd, 163) == 1 then ymode = 2 else ymode = 0 end
                end
                for i = 1, 4 do topModes[4 * mbx + i] = ymode; leftModes[i] = ymode end
            else
                for y = 0, 3 do
                    local lm = leftModes[y + 1]
                    for x = 0, 3 do
                        local pb = (topModes[4 * mbx + x + 1] * 10 + lm) * 9
                        local i = KY4[getBit(bd, T_BMODES[pb + 1]) + 1]
                        while i > 0 do
                            i = KY4[2 * i + getBit(bd, T_BMODES[pb + i + 1]) + 1]
                        end
                        lm = -i
                        imodes[y * 4 + x + 1] = lm
                        topModes[4 * mbx + x + 1] = lm
                    end
                    leftModes[y + 1] = lm
                end
            end
            local uvmode
            if getBit(bd, 142) == 0 then uvmode = 0
            elseif getBit(bd, 114) == 0 then uvmode = 2
            elseif getBit(bd, 183) == 1 then uvmode = 1
            else uvmode = 3 end
            for i = 1, 384 do coeffs[i] = 0 end
            local tnz = topNz[mbx + 1]
            local nzAny = false
            local dqs = dqm[seg + 1]
            if skip == 0 then
                local first, tY
                if not isI4 then
                    for i = 1, 16 do y2[i] = 0 end
                    local ctx = tnz[9] + leftNz[9]
                    local nz = getCoeffs(tbd, probs, 1, ctx, dqs.y2dc, dqs.y2ac, 0, y2, 0)
                    local f = (nz > 0) and 1 or 0
                    tnz[9], leftNz[9] = f, f
                    if nz > 1 then
                        wht(y2, coeffs)
                    else
                        local dc0 = floor((y2[1] + 3) / 8)
                        for i = 0, 15 do coeffs[i * 16 + 1] = dc0 end
                    end
                    first, tY = 1, 0
                else
                    first, tY = 0, 3
                end
                for y = 0, 3 do
                    local l = leftNz[y + 1]
                    for x = 0, 3 do
                        local ctx = l + tnz[x + 1]
                        local nz = getCoeffs(tbd, probs, tY, ctx, dqs.y1dc, dqs.y1ac, first, coeffs, (y * 4 + x) * 16)
                        l = (nz > first) and 1 or 0
                        tnz[x + 1] = l
                        if nz > 1 or coeffs[(y * 4 + x) * 16 + 1] ~= 0 then nzAny = true end
                    end
                    leftNz[y + 1] = l
                end
                for ch = 0, 2, 2 do
                    for y = 0, 1 do
                        local l = leftNz[5 + ch + y]
                        for x = 0, 1 do
                            local ctx = l + tnz[5 + ch + x]
                            local nz = getCoeffs(tbd, probs, 2, ctx, dqs.uvdc, dqs.uvac, 0, coeffs, 256 + (ch * 2 + y * 2 + x) * 16)
                            l = (nz > 0) and 1 or 0
                            tnz[5 + ch + x] = l
                            if nz > 0 then nzAny = true end
                        end
                        leftNz[5 + ch + y] = l
                    end
                end
            else
                for i = 1, 8 do tnz[i] = 0; leftNz[i] = 0 end
                if not isI4 then tnz[9] = 0; leftNz[9] = 0 end
            end
            if filterType > 0 then
                local fi = fstr[seg + 1][(isI4 and 2 or 1)]
                finfo[mby * mbw + mbx + 1] = { limit = fi.limit, ilevel = fi.ilevel, hth = fi.hth,
                    inner = (fi.inner == 1 or nzAny) }
            end
            local x0, y0 = mbx * 16, mby * 16
            for i = 0, 15 do
                WY[wi(SY, i, -1)] = (mby > 0) and Y[(y0 - 1) * ys + x0 + i + 1] or 127
                WY[wi(SY, -1, i)] = (mbx > 0) and Y[(y0 + i) * ys + x0 - 1 + 1] or 129
            end
            if mby == 0 then WY[wi(SY, -1, -1)] = 127
            elseif mbx == 0 then WY[wi(SY, -1, -1)] = 129
            else WY[wi(SY, -1, -1)] = Y[(y0 - 1) * ys + x0 - 1 + 1] end
            for i = 16, 19 do
                local v
                if mby == 0 then v = 127
                elseif mbx == mbw - 1 then v = Y[(y0 - 1) * ys + x0 + 15 + 1]
                else v = Y[(y0 - 1) * ys + x0 + i + 1] end
                WY[wi(SY, i, -1)] = v
                WY[wi(SY, i, 3)] = v
                WY[wi(SY, i, 7)] = v
                WY[wi(SY, i, 11)] = v
            end
            local cx0, cy0 = mbx * 8, mby * 8
            for pl = 1, 2 do
                local W, P = (pl == 1) and WU or WV, (pl == 1) and U or V
                for i = 0, 7 do
                    W[wi(SU, i, -1)] = (mby > 0) and P[(cy0 - 1) * uvs + cx0 + i + 1] or 127
                    W[wi(SU, -1, i)] = (mbx > 0) and P[(cy0 + i) * uvs + cx0 - 1 + 1] or 129
                end
                if mby == 0 then W[wi(SU, -1, -1)] = 127
                elseif mbx == 0 then W[wi(SU, -1, -1)] = 129
                else W[wi(SU, -1, -1)] = P[(cy0 - 1) * uvs + cx0 - 1 + 1] end
            end
            if not isI4 then
                predBig(WY, SY, 16, ymode, mbx, mby)
                for by = 0, 3 do for bx = 0, 3 do
                    idctAdd(coeffs, (by * 4 + bx) * 16, WY, SY, bx * 4, by * 4)
                end end
            else
                for by = 0, 3 do for bx = 0, 3 do
                    pred4(WY, SY, bx * 4, by * 4, imodes[by * 4 + bx + 1])
                    idctAdd(coeffs, (by * 4 + bx) * 16, WY, SY, bx * 4, by * 4)
                end end
            end
            predBig(WU, SU, 8, uvmode, mbx, mby)
            predBig(WV, SU, 8, uvmode, mbx, mby)
            for by = 0, 1 do for bx = 0, 1 do
                idctAdd(coeffs, 256 + (by * 2 + bx) * 16, WU, SU, bx * 4, by * 4)
                idctAdd(coeffs, 256 + (4 + by * 2 + bx) * 16, WV, SU, bx * 4, by * 4)
            end end
            for y = 0, 15 do
                local o = (y0 + y) * ys + x0 + 1
                for x = 0, 15 do Y[o + x] = WY[wi(SY, x, y)] end
            end
            for y = 0, 7 do
                local o = (cy0 + y) * uvs + cx0 + 1
                for x = 0, 7 do
                    U[o + x] = WU[wi(SU, x, y)]
                    V[o + x] = WV[wi(SU, x, y)]
                end
            end
        end
    end
    if filterType > 0 then
        for mby = 0, mbh - 1 do
            for mbx = 0, mbw - 1 do
                local fi = finfo[mby * mbw + mbx + 1]
                if fi.limit > 0 then
                    local yp = (mby * 16) * ys + mbx * 16 + 1
                    local up = (mby * 8) * uvs + mbx * 8 + 1
                    local limit = fi.limit
                    if filterType == 1 then
                        if mbx > 0 then simpleLoop(Y, yp, 1, ys, limit + 4) end
                        if fi.inner then for k = 1, 3 do simpleLoop(Y, yp + 4 * k, 1, ys, limit) end end
                        if mby > 0 then simpleLoop(Y, yp, ys, 1, limit + 4) end
                        if fi.inner then for k = 1, 3 do simpleLoop(Y, yp + 4 * k * ys, ys, 1, limit) end end
                    else
                        local il, ht = fi.ilevel, fi.hth
                        if mbx > 0 then
                            loop26(Y, yp, 1, ys, 16, limit + 4, il, ht)
                            loop26(U, up, 1, uvs, 8, limit + 4, il, ht)
                            loop26(V, up, 1, uvs, 8, limit + 4, il, ht)
                        end
                        if fi.inner then
                            for k = 1, 3 do loop24(Y, yp + 4 * k, 1, ys, 16, limit, il, ht) end
                            loop24(U, up + 4, 1, uvs, 8, limit, il, ht)
                            loop24(V, up + 4, 1, uvs, 8, limit, il, ht)
                        end
                        if mby > 0 then
                            loop26(Y, yp, ys, 1, 16, limit + 4, il, ht)
                            loop26(U, up, uvs, 1, 8, limit + 4, il, ht)
                            loop26(V, up, uvs, 1, 8, limit + 4, il, ht)
                        end
                        if fi.inner then
                            for k = 1, 3 do loop24(Y, yp + 4 * k * ys, ys, 1, 16, limit, il, ht) end
                            loop24(U, up + 4 * uvs, uvs, 1, 8, limit, il, ht)
                            loop24(V, up + 4 * uvs, uvs, 1, 8, limit, il, ht)
                        end
                    end
                end
            end
        end
    end
    return w, h, Y, U, V, ys, uvs
end
local function multHi(v, c) return floor(v * c / 256) end
local function clip8(v)
    if v >= 0 and v < 16384 then return floor(v / 64) end
    if v < 0 then return 0 end
    return 255
end
local function yuv2rgb(y, u, v)
    local yy = multHi(y, 19077)
    return clip8(yy + multHi(v, 26149) - 14234),
        clip8(yy - multHi(u, 6419) - multHi(v, 13320) + 8708),
        clip8(yy + multHi(u, 33050) - 17685)
end
local function upsampleRows(w, h, Y, U, V, ys, uvs)
    local rgb = {}
    local cw = floor((w + 1) / 2)
    local function chroma(P, row)
        local r, o = {}, row * uvs
        for i = 1, cw do r[i] = P[o + i] end
        return r
    end
    local function pair(ytop, ybot, tu, tv, cu, cv)
        local function emit(yrow, uarr, varr)
            local yo = yrow * ys
            local ro = yrow * w * 3
            for x = 0, w - 1 do
                local r, g, b = yuv2rgb(Y[yo + x + 1], uarr[x], varr[x])
                rgb[ro + x * 3 + 1], rgb[ro + x * 3 + 2], rgb[ro + x * 3 + 3] = r, g, b
            end
        end
        local function interp(ta, ca, bottomRow)
            local out = {}
            local last = floor((w - 1) / 2)
            local tl, l = ta[1], ca[1]
            local function first(a, b) return floor((3 * a + b + 2) / 4) end
            if bottomRow then out[0] = first(l, tl) else out[0] = first(tl, l) end
            local o1 = {}
            for x = 1, last do
                local t, c = ta[x + 1], ca[x + 1]
                local avg = tl + t + l + c + 8
                local d12 = floor((avg + 2 * (t + l)) / 8)
                local d03 = floor((avg + 2 * (tl + c)) / 8)
                if not bottomRow then
                    out[2 * x - 1] = floor((d12 + tl) / 2)
                    out[2 * x] = floor((d03 + t) / 2)
                else
                    out[2 * x - 1] = floor((d03 + l) / 2)
                    out[2 * x] = floor((d12 + c) / 2)
                end
                tl, l = t, c
            end
            if w % 2 == 0 then
                if bottomRow then out[w - 1] = first(l, tl) else out[w - 1] = first(tl, l) end
            end
            return out
        end
        emit(ytop, interp(tu, cu, false), interp(tv, cv, false))
        if ybot then emit(ybot, interp(tu, cu, true), interp(tv, cv, true)) end
    end
    local c0u, c0v = chroma(U, 0), chroma(V, 0)
    pair(0, nil, c0u, c0v, c0u, c0v)
    local k = 1
    local tu, tv = c0u, c0v
    while 2 * k - 1 < h do
        local ytop = 2 * k - 1
        local ybot = 2 * k
        if ybot >= h then ybot = nil end
        local cu, cv
        if ybot then
            cu, cv = chroma(U, k), chroma(V, k)
            pair(ytop, ybot, tu, tv, cu, cv)
        else
            pair(ytop, nil, tu, tv, tu, tv)
        end
        if ybot then tu, tv = cu, cv end
        k = k + 1
    end
    return rgb
end
local POW2 = {}
for i = 0, 40 do POW2[i] = 2 ^ i end
local function newBR(s, pos, e)
    return { s = s, p = pos, e = e, val = 0, cnt = 0 }
end
local function rb(br, n)
    if n == 0 then return 0 end
    while br.cnt < n do
        local p = br.p
        local b = 0
        if p <= br.e then b = sbyte(br.s, p) or 0 end
        br.val = br.val + b * POW2[br.cnt]
        br.cnt = br.cnt + 8
        br.p = p + 1
    end
    local r = br.val % POW2[n]
    br.val = floor(br.val / POW2[n])
    br.cnt = br.cnt - n
    return r
end
local function buildHuff(lens, n)
    local count = {}
    for l = 0, 15 do count[l] = 0 end
    local nonzero, last = 0, 0
    for i = 1, n do
        local l = lens[i] or 0
        if l > 0 then count[l] = count[l] + 1; nonzero = nonzero + 1; last = i - 1 end
    end
    if nonzero == 0 then return { single = 0 } end
    if nonzero == 1 then return { single = last } end
    local offs = {}
    offs[1] = 0
    for l = 1, 15 do offs[l + 1] = offs[l] + count[l] end
    local sorted = {}
    for i = 1, n do
        local l = lens[i] or 0
        if l > 0 then
            sorted[offs[l] + 1] = i - 1
            offs[l] = offs[l] + 1
        end
    end
    return { count = count, sorted = sorted }
end
local function readSym(br, h)
    if h.single then return h.single end
    local code, first, index = 0, 0, 0
    local count = h.count
    for len = 1, 15 do
        code = code + rb(br, 1)
        local c = count[len]
        if code - c < first then return h.sorted[index + (code - first) + 1] end
        index = index + c
        first = (first + c) * 2
        code = code * 2
    end
    error('VP8L: плохой код Хаффмана')
end
local CL_ORDER = { 17, 18, 0, 1, 2, 3, 4, 5, 16, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 }
local function readHuffCode(br, alphabet)
    local lens = {}
    if rb(br, 1) == 1 then
        local nsym = rb(br, 1) + 1
        local firstBits = rb(br, 1)
        local s0 = rb(br, firstBits == 0 and 1 or 8)
        lens[s0 + 1] = 1
        if nsym == 2 then
            local s1 = rb(br, 8)
            lens[s1 + 1] = 1
        end
        return buildHuff(lens, alphabet)
    end
    local ncodes = rb(br, 4) + 4
    local cll = {}
    for i = 1, 19 do cll[i] = 0 end
    for i = 1, ncodes do cll[CL_ORDER[i] + 1] = rb(br, 3) end
    local clh = buildHuff(cll, 19)
    local maxSym
    if rb(br, 1) == 1 then
        local lnb = 2 + 2 * rb(br, 3)
        maxSym = 2 + rb(br, lnb)
    else
        maxSym = alphabet
    end
    local sym, prev = 0, 8
    while sym < alphabet do
        if maxSym == 0 then break end
        maxSym = maxSym - 1
        local cl = readSym(br, clh)
        if cl < 16 then
            lens[sym + 1] = cl
            sym = sym + 1
            if cl ~= 0 then prev = cl end
        else
            local useprev = (cl == 16)
            local slot = cl - 16
            local extra = (slot == 0) and 2 or ((slot == 1) and 3 or 7)
            local off = (slot == 2) and 11 or 3
            local rep = rb(br, extra) + off
            if sym + rep > alphabet then error('VP8L: повтор длин за пределом') end
            local len = useprev and prev or 0
            for _ = 1, rep do lens[sym + 1] = len; sym = sym + 1 end
        end
    end
    return buildHuff(lens, alphabet)
end
local function prefixValue(br, prefix)
    if prefix < 4 then return prefix + 1 end
    local extra = floor((prefix - 2) / 2)
    local offset = (2 + (prefix % 2)) * POW2[extra]
    return offset + rb(br, extra) + 1
end
local function ch4(x)
    return floor(x / 16777216), floor(x / 65536) % 256, floor(x / 256) % 256, x % 256
end
local function pack4(a, r, g, b) return a * 16777216 + r * 65536 + g * 256 + b end
local function mul32(a, b)
    local lo = b % 65536
    local hi = floor(b / 65536)
    return ((a * lo) % 4294967296 + ((a * hi) % 65536) * 65536) % 4294967296
end
local decodeImageStream
local function applyInverse(tr, px, w, h)
    local t = tr.type
    if t == 2 then
        for i = 1, w * h do
            local a, r, g, b = ch4(px[i])
            px[i] = pack4(a, (r + g) % 256, g, (b + g) % 256)
        end
        return px, w
    elseif t == 1 then
        local bits, bw, timg = tr.bits, tr.bw, tr.img
        local function s8(v) if v > 127 then return v - 256 end return v end
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local code = timg[(floor(y / POW2[bits])) * bw + floor(x / POW2[bits]) + 1]
                local _, cr, cg, cb = ch4(code)
                local g2r, g2b, r2b = cb, cg, cr
                local i = y * w + x + 1
                local a, r, g, b = ch4(px[i])
                local sg = s8(g)
                local nr = (r + floor((s8(g2r) * sg) / 32)) % 256
                local nb = (b + floor((s8(g2b) * sg) / 32) + floor((s8(r2b) * s8(nr)) / 32)) % 256
                px[i] = pack4(a, nr, g, nb)
            end
        end
        return px, w
    elseif t == 0 then
        local bits, bw, timg = tr.bits, tr.bw, tr.img
        local function avg2(a, b)
            local aa, ar, ag, ab = ch4(a)
            local ba, br_, bg, bb = ch4(b)
            return pack4(floor((aa + ba) / 2), floor((ar + br_) / 2), floor((ag + bg) / 2), floor((ab + bb) / 2))
        end
        local function addpx(a, b)
            local aa, ar, ag, ab = ch4(a)
            local ba, br_, bg, bb = ch4(b)
            return pack4((aa + ba) % 256, (ar + br_) % 256, (ag + bg) % 256, (ab + bb) % 256)
        end
        local function pr(mode, L, T, TR, TL)
            if mode == 0 then return 0xFF000000
            elseif mode == 1 then return L
            elseif mode == 2 then return T
            elseif mode == 3 then return TR
            elseif mode == 4 then return TL
            elseif mode == 5 then return avg2(avg2(L, TR), T)
            elseif mode == 6 then return avg2(L, TL)
            elseif mode == 7 then return avg2(L, T)
            elseif mode == 8 then return avg2(TL, T)
            elseif mode == 9 then return avg2(T, TR)
            elseif mode == 10 then return avg2(avg2(L, TL), avg2(T, TR))
            elseif mode == 11 then
                local la, lr, lg, lb = ch4(L)
                local ta, tr_, tg, tb = ch4(T)
                local ca, cr, cg, cb = ch4(TL)
                local pL = abs(ta - ca) + abs(tr_ - cr) + abs(tg - cg) + abs(tb - cb)
                local pT = abs(la - ca) + abs(lr - cr) + abs(lg - cg) + abs(lb - cb)
                if pL < pT then return L else return T end
            elseif mode == 12 then
                local la, lr, lg, lb = ch4(L)
                local ta, tr_, tg, tb = ch4(T)
                local ca, cr, cg, cb = ch4(TL)
                return pack4(clip(la + ta - ca), clip(lr + tr_ - cr), clip(lg + tg - cg), clip(lb + tb - cb))
            elseif mode == 13 then
                local av = avg2(L, T)
                local aa, ar, ag, ab = ch4(av)
                local ca, cr, cg, cb = ch4(TL)
                local function hf(a, b)
                    local d = a - b
                    if d >= 0 then d = floor(d / 2) else d = -floor(-d / 2) end
                    return clip(a + d)
                end
                return pack4(hf(aa, ca), hf(ar, cr), hf(ag, cg), hf(ab, cb))
            end
            return 0xFF000000
        end
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local i = y * w + x + 1
                local pred
                if y == 0 then
                    if x == 0 then pred = 0xFF000000 else pred = px[i - 1] end
                elseif x == 0 then
                    pred = px[i - w]
                else
                    local mode = floor(timg[floor(y / POW2[bits]) * bw + floor(x / POW2[bits]) + 1] / 256) % 16
                    pred = pr(mode, px[i - 1], px[i - w], px[i - w + 1], px[i - w - 1])
                end
                px[i] = addpx(px[i], pred)
            end
        end
        return px, w
    else
        local pal, np = tr.pal, tr.ncol
        local wb = tr.bits
        local ow = tr.xsize
        local out = {}
        if wb == 0 then
            for i = 1, ow * h do
                local idx = floor(px[i] / 256) % 256
                out[i] = (idx < np) and pal[idx + 1] or 0
            end
        else
            local bpp = 8 / POW2[wb]
            local mask = POW2[bpp] - 1
            local pw = tr.pw
            for y = 0, h - 1 do
                for x = 0, ow - 1 do
                    local packed = floor(px[y * pw + floor(x / POW2[wb]) + 1] / 256) % 256
                    local idx = floor(packed / POW2[(x % POW2[wb]) * bpp]) % POW2[bpp]
                    out[y * ow + x + 1] = (idx < np) and pal[idx + 1] or 0
                end
            end
        end
        return out, ow
    end
end
local DIST_MAP = T_C2P
decodeImageStream = function(br, xsize, ysize, level0)
    local transforms = {}
    local origX = xsize
    if level0 then
        while rb(br, 1) == 1 do
            local tt = rb(br, 2)
            local tr = { type = tt, xsize = xsize }
            if tt == 0 or tt == 1 then
                tr.bits = rb(br, 3) + 2
                tr.bw = floor((xsize + POW2[tr.bits] - 1) / POW2[tr.bits])
                local bh = floor((ysize + POW2[tr.bits] - 1) / POW2[tr.bits])
                tr.img = decodeImageStream(br, tr.bw, bh, false)
            elseif tt == 3 then
                local ncol = rb(br, 8) + 1
                local bits = (ncol > 16) and 0 or ((ncol > 4) and 1 or ((ncol > 2) and 2 or 3))
                local pal = decodeImageStream(br, ncol, 1, false)
                for i = 2, ncol do
                    local pa, pr_, pg, pb = ch4(pal[i - 1])
                    local ca, cr, cg, cb = ch4(pal[i])
                    pal[i] = pack4((pa + ca) % 256, (pr_ + cr) % 256, (pg + cg) % 256, (pb + cb) % 256)
                end
                tr.pal, tr.ncol, tr.bits = pal, ncol, bits
                tr.pw = floor((xsize + POW2[bits] - 1) / POW2[bits])
                xsize = tr.pw
            end
            transforms[#transforms + 1] = tr
        end
    end
    local cacheBits = 0
    if rb(br, 1) == 1 then
        cacheBits = rb(br, 4)
        if cacheBits < 1 or cacheBits > 11 then error('VP8L: плохой размер кэша') end
    end
    local metaBits, metaW, meta, ngroups = 0, 0, nil, 1
    if level0 and rb(br, 1) == 1 then
        metaBits = rb(br, 3) + 2
        metaW = floor((xsize + POW2[metaBits] - 1) / POW2[metaBits])
        local mh = floor((ysize + POW2[metaBits] - 1) / POW2[metaBits])
        meta = decodeImageStream(br, metaW, mh, false)
        for i = 1, metaW * mh do
            local g = floor(meta[i] / 256) % 65536
            meta[i] = g
            if g + 1 > ngroups then ngroups = g + 1 end
        end
    end
    local cacheSize = (cacheBits > 0) and POW2[cacheBits] or 0
    local groups = {}
    for g = 1, ngroups do
        groups[g] = {
            readHuffCode(br, 256 + 24 + cacheSize),
            readHuffCode(br, 256),
            readHuffCode(br, 256),
            readHuffCode(br, 256),
            readHuffCode(br, 40),
        }
    end
    local total = xsize * ysize
    local px = {}
    local cache = {}
    local pos = 0
    while pos < total do
        local x, y = pos % xsize, floor(pos / xsize)
        local grp = groups[1]
        if meta then grp = groups[meta[floor(y / POW2[metaBits]) * metaW + floor(x / POW2[metaBits]) + 1] + 1] end
        local code = readSym(br, grp[1])
        if code < 256 then
            local r = readSym(br, grp[2])
            local b = readSym(br, grp[3])
            local a = readSym(br, grp[4])
            local v = a * 16777216 + r * 65536 + code * 256 + b
            pos = pos + 1
            px[pos] = v
            if cacheBits > 0 then cache[floor(mul32(0x1e35a7bd, v) / POW2[32 - cacheBits])] = v end
        elseif code < 280 then
            local len = prefixValue(br, code - 256)
            local dsym = readSym(br, grp[5])
            local dcode = prefixValue(br, dsym)
            local dist
            if dcode > 120 then
                dist = dcode - 120
            else
                local dc = DIST_MAP[dcode]
                local yoff = floor(dc / 16)
                local xoff = 8 - (dc % 16)
                dist = yoff * xsize + xoff
                if dist < 1 then dist = 1 end
            end
            if dist > pos or pos + len > total then error('VP8L: плохая ссылка назад') end
            for _ = 1, len do
                pos = pos + 1
                local v = px[pos - dist]
                px[pos] = v
                if cacheBits > 0 then cache[floor(mul32(0x1e35a7bd, v) / POW2[32 - cacheBits])] = v end
            end
        else
            local v = cache[code - 280] or 0
            pos = pos + 1
            px[pos] = v
            if cacheBits > 0 then cache[floor(mul32(0x1e35a7bd, v) / POW2[32 - cacheBits])] = v end
        end
    end
    if not level0 then return px end
    local curW = xsize
    for i = #transforms, 1, -1 do
        local tr = transforms[i]
        px, curW = applyInverse(tr, px, (tr.type == 3) and tr.pw or tr.xsize, ysize)
    end
    return px, curW
end
local function decodeVP8L(s, pos, size)
    if sbyte(s, pos) ~= 0x2f then error('VP8L: нет сигнатуры') end
    local br = newBR(s, pos + 1, pos + size - 1)
    local w = rb(br, 14) + 1
    local h = rb(br, 14) + 1
    rb(br, 1)
    rb(br, 3)
    local px = decodeImageStream(br, w, h, true)
    return w, h, px
end
local function decodeAlpha(s, pos, size, w, h)
    local hdr = sbyte(s, pos)
    local comp = hdr % 4
    local filter = floor(hdr / 4) % 4
    local a = {}
    if comp == 0 then
        for i = 1, w * h do a[i] = sbyte(s, pos + i) or 255 end
    else
        local br = newBR(s, pos + 1, pos + size - 1)
        local px = decodeImageStream(br, w, h, true)
        for i = 1, w * h do a[i] = floor(px[i] / 256) % 256 end
    end
    if filter > 0 then
        local out = {}
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local i = y * w + x + 1
                local v = a[i]
                local pred
                if y == 0 then
                    pred = (x == 0) and 0 or out[i - 1]
                elseif x == 0 then
                    pred = out[i - w]
                elseif filter == 1 then
                    pred = out[i - 1]
                elseif filter == 2 then
                    pred = out[i - w]
                else
                    pred = clip(out[i - 1] + out[i - w] - out[i - w - 1])
                end
                out[i] = (v + pred) % 256
            end
        end
        a = out
    end
    return a
end
local M = {}
function M.decode(s)
    if s:sub(1, 4) ~= 'RIFF' or s:sub(9, 12) ~= 'WEBP' then error('это не WebP') end
    local p = 13
    local alph, vp8, vp8l
    while p + 8 <= #s + 1 do
        local tag = s:sub(p, p + 3)
        local sz = u32(s, p + 4)
        local dp = p + 8
        if tag == 'ALPH' then alph = { dp, sz }
        elseif tag == 'VP8 ' then vp8 = { dp, sz }
        elseif tag == 'VP8L' then vp8l = { dp, sz } end
        p = dp + sz + (sz % 2)
    end
    local rgba = {}
    if vp8 then
        local w, h, Y, U, V, ys, uvs = decodeVP8Planes(s, vp8[1], vp8[2])
        local rgb = upsampleRows(w, h, Y, U, V, ys, uvs)
        local al
        if alph then
            local ok, r = pcall(decodeAlpha, s, alph[1], alph[2], w, h)
            if ok then al = r end
        end
        for i = 1, w * h do
            rgba[(i - 1) * 4 + 1] = rgb[(i - 1) * 3 + 1]
            rgba[(i - 1) * 4 + 2] = rgb[(i - 1) * 3 + 2]
            rgba[(i - 1) * 4 + 3] = rgb[(i - 1) * 3 + 3]
            rgba[(i - 1) * 4 + 4] = al and al[i] or 255
        end
        return w, h, rgba
    elseif vp8l then
        local w, h, px = decodeVP8L(s, vp8l[1], vp8l[2])
        for i = 1, w * h do
            local a, r, g, b = ch4(px[i])
            rgba[(i - 1) * 4 + 1], rgba[(i - 1) * 4 + 2], rgba[(i - 1) * 4 + 3], rgba[(i - 1) * 4 + 4] = r, g, b, a
        end
        return w, h, rgba
    end
    error('WebP: нет данных изображения')
end
return M
end)()
local function parseItemsBin(s)
    local n = #s
    if s:sub(1, 4) ~= 'ITM2' then return nil, 'неизвестный формат items.bin' end
    local byte, sub, find = string.byte, string.sub, string.find
    local function u16(p)
        local a, b = byte(s, p, p + 1)
        if not b then return nil end
        return a + b * 256
    end
    local function goodName(nm)
        if find(nm, '\0', 1, true) then return false end
        if find(nm, '[\1-\8\11\12\14-\31]') then return false end
        return isUtf8(nm)
    end
    local function readRec(p, prev)
        local id, nl = u16(p), u16(p + 4)
        if not id or not nl or nl > 300 then return nil end
        if id <= prev or id > prev + 4000 then return nil end
        local name = sub(s, p + 6, p + 5 + nl)
        if #name ~= nl or not goodName(name) then return nil end
        local q = p + 6 + nl
        local dl = u16(q)
        if not dl or dl > 8000 then return nil end
        q = q + 2 + dl + 13
        local sl = u16(q)
        if not sl or sl > 3000 then return nil end
        local xp = q + 2
        q = q + 2 + sl + 3 + 1
        for _ = 1, 3 do
            local c = byte(s, q)
            if not c then return nil end
            q = q + 1 + 2 * c
        end
        if q > n + 1 then return nil end
        return id, name, q, p + 8 + nl, dl, xp, sl
    end
    local function confirmed(q, id)
        if q == n + 1 then return true end
        local id2, nl = u16(q), u16(q + 4)
        if not id2 or not nl or id2 <= id or id2 > id + 4000 or nl > 300 then return false end
        local nm = sub(s, q + 6, q + 5 + nl)
        return #nm == nl and goodName(nm)
    end
    local p = 6
    for _ = 1, byte(s, 5) do p = p + 1 + (byte(s, p) or 0) end
    local first
    for off = 0, 16 do
        local id, _, q = readRec(p + off, 0)
        if id and id < 50 and confirmed(q, id) then first = p + off break end
    end
    if not first then return nil, 'не нашёл первую запись в items.bin' end
    local list, prev = {}, 0
    p = first
    while p <= n do
        local id, name, q, dp, dl, xp, xl = readRec(p, prev)
        if id and confirmed(q, id) then
            if name ~= '' then list[#list + 1] = { id = id, name = name, dp = dp, dl = dl, xp = xp, xl = xl } end
            prev, p = id, q
        else
            local from = id and (p + 8) or p
            local nextP
            for r = from, math.min(n, from + 20000) do
                local rid, _, rq = readRec(r, prev)
                if rid and confirmed(rq, rid) then
                    local rid2, _, rq2 = readRec(rq, rid)
                    if rq == n + 1 or (rid2 and confirmed(rq2, rid2)) then nextP = r break end
                end
            end
            if not nextP then break end
            p = nextP
        end
    end
    if #list == 0 then return nil, 'список предметов пустой' end
    return list
end
local function d3dTexture(w, h, px)
    local dev = ffi.cast('void**', 0xC97C28)[0]
    if dev == nil then return nil end
    local vt = ffi.cast('void***', dev)[0]
    local create = ffi.cast('aks_fnCreateTex', vt[23])
    local pp = ffi.new('void*[1]')
    if create(dev, w, h, 1, 0, 21, 1, pp, nil) ~= 0 then return nil end
    local tex = pp[0]
    local tvt = ffi.cast('void***', tex)[0]
    local lr = ffi.new('aks_lockrect[1]')
    if ffi.cast('aks_fnLock', tvt[19])(tex, lr, nil, 0) ~= 0 then
        ffi.cast('aks_fnRelease', tvt[2])(tex)
        return nil
    end
    local dst = ffi.cast('uint8_t*', lr[0].pBits)
    for y = 0, h - 1 do
        ffi.copy(dst + y * lr[0].Pitch, px + y * w * 4, w * 4)
    end
    ffi.cast('aks_fnUnlock', tvt[20])(tex)
    return tex
end
local function mimTexture(w, h, px)
    if not imgui.CreateTextureFromFileInMemory then return nil end
    local hdr = string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        w % 256, math.floor(w / 256), h % 256, math.floor(h / 256), 32, 0x28)
    local s = hdr .. ffi.string(px, w * h * 4)
    return imgui.CreateTextureFromFileInMemory(ffi.cast('const char*', s), #s)
end

local M = {}
local PER_FRAME, LIMIT = 1, 250
local zip, ents, alias, byName = nil, {}, {}, {}
local slotById = {}
local cache, used, live, budget, now = {}, {}, 0, 0, 0
local sweepAt = 0
local cacheDir
local d3dBroken, mimBroken = false, false

local function lower(s)
    s = s:lower():gsub('[\208\209][\128-\191]', function(c)
        local a, b = c:byte(1, 2)
        if a == 208 then
            if b >= 144 and b <= 159 then return '\208' .. string.char(b + 32) end
            if b >= 160 and b <= 175 then return '\209' .. string.char(b - 32) end
            if b >= 128 and b <= 143 then return '\209' .. string.char(b + 16) end
        end
        return c
    end)
    return s
end

local function short(s) return (s:gsub('%s*%([^()]*%)$', '')) end

local function open()
    local path
    local game = getGameDirectory()
    for _, p in ipairs({ game .. '\\arizona\\items.zip', game .. '\\items.zip' }) do
        if fileExists(p) then path = p break end
    end
    if not path then error('не найден items.zip в папке игры', 0) end
    local z, err = zipOpen(path)
    if not z then error(err, 0) end
    local binEnt, aliasEnt, small = nil, nil, {}
    for _, e in ipairs(z.list) do
        local size, big = e.name:match('^icons/(%d+)/(%d+)%.webp$')
        if size then
            size, big = tonumber(size), tonumber(big)
            M.sizes = M.sizes or {}
            M.sizes[size] = true
            M.bigs = M.bigs or {}
            if not M.bigs[big] or size > M.bigs[big].size then M.bigs[big] = { e = e, size = size } end
        end
        local n48 = e.name:match('^icons/48/(%d+)%.webp$')
        local n24 = e.name:match('^icons/24/(%d+)%.webp$')
        if n48 then ents[tonumber(n48)] = e
        elseif n24 then small[tonumber(n24)] = e
        elseif e.name == 'icons/aliases.json' then aliasEnt = e
        elseif e.name == 'items.bin' or e.name:sub(-10) == '/items.bin' then binEnt = e end
    end
    for id, e in pairs(small) do ents[id] = ents[id] or e end
    if aliasEnt then
        local text = zipRead(z, aliasEnt)
        for k, v in (text or ''):gmatch('"(%d+)"%s*:%s*(%d+)') do alias[tonumber(k)] = tonumber(v) end
    end
    z.list = nil
    zip = z
    local data = binEnt and zipRead(z, binEnt)
    local items = data and parseItemsBin(data)
    for _, it in ipairs(items or {}) do
        M.names = M.names or {}
        M.names[it.id] = it.name
        local name = lower(it.name)
        byName[name] = byName[name] or it.id
        byName[short(name)] = byName[short(name)] or it.id
        local slot = data:byte(it.dp + it.dl + 2)
        if slot and slot <= 10 then slotById[it.id] = slot end
    end
end

function M.init(dir)
    cacheDir = dir
    local ok, err = pcall(open)
    return ok, err
end

function M.slot(id)
    return id and slotById[id] and slotById[id] + 1
end

function M.idByName(name)
    local n = lower(name)
    return byName[n] or byName[short(n)]
end

local function release(key)
    local t = cache[key]
    if t then
        pcall(function()
            if t[2] == 'd3d' then
                local vt = ffi.cast('void***', t[1])[0]
                ffi.cast('aks_fnRelease', vt[2])(t[1])
            elseif imgui.ReleaseTexture then
                imgui.ReleaseTexture(t[1])
            end
        end)
        live = live - 1
    end
    cache[key], used[key] = nil, nil
end

function M.begin()
    budget, now = PER_FRAME, os.clock()
    if live > LIMIT and now >= sweepAt then
        sweepAt = now + 0.5
        for key, t in pairs(cache) do
            if t and now - (used[key] or 0) > 3 then release(key) end
        end
    end
end

local function trimSmear(buf, w, h)
    if w < 40 or h < 40 then return end
    local function solid(y)
        local n = 0
        for x = 0, w - 1 do
            if buf[(y * w + x) * 4 + 3] > 128 then n = n + 1 end
        end
        return n >= w * 0.1
    end
    local base = h - 1
    while base > h * 0.9 and not solid(base) do base = base - 1 end
    if not solid(base) then return end
    local ref = base - 2
    local function differs(y)
        local sum, n = 0, 0
        for x = 0, w - 1 do
            local p, q = (y * w + x) * 4, (ref * w + x) * 4
            local pa, qa = buf[p + 3], buf[q + 3]
            if pa > 32 or qa > 32 then
                n = n + 1
                for c = 0, 2 do sum = sum + math.abs(buf[p + c] * pa - buf[q + c] * qa) / 255 end
                sum = sum + math.abs(pa - qa)
            end
        end
        return n > 0 and sum / n / 4 or 255
    end
    local top, miss = ref, 0
    for y = ref - 1, math.floor(h / 2), -1 do
        if differs(y) <= 9 then
            top, miss = y, 0
        else
            miss = miss + 1
            if miss > 1 then break end
        end
    end
    local n = h - top
    if n < h * 0.07 then return end
    for y = h - 1, n, -1 do ffi.copy(buf + y * w * 4, buf + (y - n) * w * 4, w * 4) end
    ffi.fill(buf, n * w * 4)
    local soft = math.floor(h * 0.1)
    for k = 0, soft - 1 do
        local row = (h - 1 - k) * w * 4
        for x = 0, w - 1 do buf[row + x * 4 + 3] = math.floor(buf[row + x * 4 + 3] * k / soft) end
    end
    return n
end

local function load(id, ent, raw)
    local path = cacheDir .. '\\' .. id .. '.ic'
    local w, h, buf
    local f = io.open(path, 'rb')
    if f then
        local hd = f:read(8)
        if hd and #hd == 8 then
            local cw, ch, size = rd16(hd, 1), rd16(hd, 3), rd32(hd, 5)
            if size == ent.csize and cw > 0 and cw <= 256 and ch > 0 and ch <= 256 then
                local body = f:read(cw * ch * 4)
                if body and #body == cw * ch * 4 then
                    w, h = cw, ch
                    buf = ffi.new('uint8_t[?]', #body)
                    ffi.copy(buf, body, #body)
                end
            end
        end
        f:close()
    end
    if not buf then
        local data = zipRead(zip, ent)
        if not data then return end
        local rgba
        w, h, rgba = webp.decode(data)
        buf = ffi.new('uint8_t[?]', w * h * 4)
        for i = 0, w * h - 1 do
            buf[i * 4] = rgba[i * 4 + 3]
            buf[i * 4 + 1] = rgba[i * 4 + 2]
            buf[i * 4 + 2] = rgba[i * 4 + 1]
            buf[i * 4 + 3] = rgba[i * 4 + 4]
        end
        if not doesDirectoryExist(cacheDir) then createDirectory(cacheDir) end
        local out = io.open(path, 'wb')
        if out then
            local c = ent.csize
            out:write(string.char(w % 256, math.floor(w / 256), h % 256, math.floor(h / 256),
                c % 256, math.floor(c / 256) % 256, math.floor(c / 65536) % 256, math.floor(c / 16777216) % 256))
            out:write(ffi.string(buf, w * h * 4))
            out:close()
        end
    end
    if not raw then trimSmear(buf, w, h) end
    if not d3dBroken then
        local ok, t = pcall(d3dTexture, w, h, buf)
        if ok and t then return { t, 'd3d' } end
        d3dBroken = true
    end
    if not mimBroken then
        local ok, t = pcall(mimTexture, w, h, buf)
        if ok and t then return { t, 'mim' } end
        mimBroken = true
    end
end

function M.get(id)
    if not zip or not id then return end
    if not ents[id] then id = alias[id] end
    local ent = id and ents[id]
    if not ent then return end
    local t = cache[id]
    if t == nil then
        if budget <= 0 then return end
        budget = budget - 1
        local ok, res = pcall(load, id, ent)
        t = ok and res or false
        cache[id] = t
        if t then live = live + 1 end
    end
    if not t then return end
    used[id] = now
    return t[1]
end

function M.big(id, lazy)
    if not zip or not id then return end
    local b = M.bigs and (M.bigs[id] or M.bigs[alias[id] or -1])
    if not b then return end
    local key = 'b' .. id
    local t = cache[key]
    if t == nil then
        if lazy then
            if os.clock() < (M.nextBig or 0) then return end
            M.nextBig = os.clock() + 0.1
        end
        local ok, res = pcall(load, key, b.e)
        t = ok and res or false
        cache[key] = t
        if t then live = live + 1 end
    end
    if not t then return end
    used[key] = now
    return t[1], b.size
end

function M.skin(id, lazy)
    if not zip or not id then return end
    local b = M.bigs and (M.bigs[id] or M.bigs[alias[id] or -1])
    local key = 's' .. id
    local t = cache[key]
    if t == nil and b then
        if not lazy or os.clock() >= (M.nextBig or 0) then
            if lazy then M.nextBig = os.clock() + 0.1 end
            local ok, res = pcall(load, 'b' .. id, b.e, true)
            t = ok and res or false
            cache[key] = t
            if t then live = live + 1 end
        end
    end
    if t then
        used[key] = now
        return t[1]
    end
    local ent = ents[id] or ents[alias[id] or -1]
    if not ent then return end
    key = 'm' .. id
    t = cache[key]
    if t == nil then
        if budget <= 0 then return end
        budget = budget - 1
        local ok, res = pcall(load, id, ent, true)
        t = ok and res or false
        cache[key] = t
        if t then live = live + 1 end
    end
    if not t then return end
    used[key] = now
    return t[1]
end

function M.has(id)
    if not zip or not id then return false end
    local a = alias[id] or -1
    local big = M.bigs and (M.bigs[id] or M.bigs[a]) and true or false
    return big or ents[id] ~= nil or ents[a] ~= nil, big
end

function M.close(quit)
    if not quit then
        for key in pairs(cache) do release(key) end
    end
    cache, used, live = {}, {}, 0
    if zip and zip.f then pcall(function() zip.f:close() end) end
    zip = nil
end

return M
end)
local MANUAL = ROOT .. '\\manual'
local manual, dirty = {}, {}
do
    local raw = decodeJson
    decodeJson = function(text)
        if type(text) ~= 'string' or not text:find('^%s*[%[{]') then error('это не JSON', 0) end
        return raw(text)
    end
end

local baseSkins = {}
local X = { skinItems = {}, labels = { jbib = 'Верх', lowr = 'Низ', m_ybanz_hand = 'Ботинки',
    m_ybanz_accs = 'Перчатки', m_ybanz_head = 'Глаза', m_ybanz_hat = 'Капюшон', accs = 'Аксессуары', hair = 'Волосы', face = 'Лицо', head = 'Голова', hand = 'Руки', feet = 'Обувь', m_ybanz_line = 'Обводка' } }

local acs, skins = {}, {}
local worn = {}
local active = false
local serverAtt = {}
local isEmulating, echo = false, {}

local utfCache = {}
local function utf(s)
    local out = utfCache[s]
    if not out then
        local rest = s:gsub('[\194-\244][\128-\191]+', '')
        out = rest:find('[\128-\255]') and u8(s) or s
        utfCache[s] = out
    end
    return out
end

local function chat(t, raw)
    sampAddChatMessage(u8:decode('{66CCFF}[FitRoom] {FFFFFF}' .. t:gsub('/frm', '{66CCFF}/frm{FFFFFF}')
        .. (raw and utf(raw) or '')), -1)
end

local function mkdir(p)
    if not doesDirectoryExist(p) then createDirectory(p) end
end

local function readOne(path)
    local f = io.open(path, 'r')
    if not f then return end
    local text = f:read('*a')
    f:close()
    local ok, data = pcall(decodeJson, text)
    if ok and type(data) == 'table' then return data end
end

local function bakPath(path)
    local work = getWorkingDirectory()
    local top, rest = path:sub(#work + 2):match('^([^\\]+)\\(.+)$')
    if not top then return path .. '.bak' end
    return work .. '\\' .. top .. '\\bak\\' .. rest .. '.bak'
end

local function bakDirs(path)
    local work = getWorkingDirectory()
    local dir = work
    for part in bakPath(path):sub(#work + 2):gmatch('([^\\]+)\\') do
        dir = dir .. '\\' .. part
        if not doesDirectoryExist(dir) then createDirectory(dir) end
    end
end

local function readJson(path) return readOne(path) or readOne(bakPath(path)) end

local function writeJson(path, data)
    mkdir(ROOT)
    local f = io.open(path .. '.tmp', 'w')
    if not f then return X.notify('не удалось сохранить файл') end
    f:write(encodeJson(data))
    f:close()
    if readOne(path) then
        bakDirs(path)
        os.remove(bakPath(path))
        os.rename(path, bakPath(path))
    else
        os.remove(path)
    end
    os.rename(path .. '.tmp', path)
end

local function list(mask)
    local names = {}
    local handle, name = findFirstFile(mask)
    if handle then
        while name do
            if name ~= '.' and name ~= '..' then names[#names + 1] = name end
            name = findNextFile(handle)
        end
        findClose(handle)
    end
    return names
end

local function jsonNames(dir)
    local seen = {}
    local copies = bakPath(dir .. '\\x'):sub(1, -7)
    for _, where in ipairs({ dir, copies }) do
        for _, f in ipairs(list(where .. '\\*')) do
            local n = f:match('^(%d+)%.json$') or f:match('^(%d+)%.json%.bak$')
            if n then seen[n] = true end
        end
    end
    return seen
end

local function saveManual()
    for key, d in pairs(dirty) do
        mkdir(MANUAL) mkdir(MANUAL .. '\\' .. d.skin)
        writeJson(MANUAL .. '\\' .. d.skin .. '\\' .. d.img .. '.json', manual[d.skin][d.img])
        dirty[key] = nil
    end
end

local function removeFile(path) os.remove(path) os.remove(bakPath(path)) end

local function saveSettings()
    X.listRev = (X.listRev or 0) + 1
    local copy = {}
    for k, v in pairs(config) do
        if k ~= 'presets' then copy[k] = v end
    end
    writeJson(ROOT .. '\\settings.json', copy)
    writeJson(ROOT .. '\\presets.json', config.presets)
end

local function namedByDff()
    local out = {}
    local f = io.open(getGameDirectory() .. '\\arizona\\NamedModels.json', 'r')
    if not f then return out end
    local ok, data = pcall(decodeJson, f:read('*a'))
    f:close()
    if ok and type(data) == 'table' then
        for id, v in pairs(data) do
            if type(v) == 'table' and type(v.name) == 'string' and tonumber(id) then
                out[v.name:lower()] = tonumber(id)
            end
        end
    end
    return out
end

local function isPos(p)
    if type(p) ~= 'table' then return false end
    for i = 1, 9 do
        if type(p[i]) ~= 'number' then return false end
    end
    return true
end

local function readBase()
    local function get(name) return readJson(BASE .. '\\' .. name .. '.json') end
    local ver = get('version')
    if not ver then return end
    local data = { items = (get('acs') or {}).items or {}, skins = (get('skins') or {}).skins,
        sets = (get('sets') or {}).sets }
    for _, skin in ipairs(ver.pos or {}) do
        for key, p in pairs((get('pos\\' .. skin) or {}).items or {}) do
            local it = data.items[key]
            if it then
                it.skins = it.skins or {}
                it.skins[skin] = p
            end
        end
    end
    return data
end

local COLLECTIONS = {
    { 'Лич', 'Лича', 'лича' }, { 'Фрирен', 'Фрирен' }, { 'Медведь', 'медведя' }, { 'Всадник', 'всадника' },
    { 'Ведьма', 'ведьмы', 'Ведьмы' }, { 'Друид', 'Друида' }, { 'Чёрный мечник', 'Черного мечника' },
    { 'Devil Company', 'Devil Company' }, { 'Масонский', 'Масонск' },
    { 'Белый панк', 'Белый панковск', 'Белая панковск' }, { 'Чёрный панк', 'Черный панковск', 'Черная панковск' },
    { 'Армейский', 'Армейск' }, { 'Самп 2015', 'Самп 2015' },
    { 'Полицейский', 'Полицейск', 'полицейского (', 'Электрическая дубинка' }, { 'Магический', 'Магическ' },
    { 'Ледяной маг', 'ледяного мага' }, { 'Новогодний маскарад', 'маскарада' },
    { 'Crimson Hearth', 'CRIMSON HEARTH', colors = { 'Red', 'Cyan', 'Yellow', 'Green', 'Purple', 'Blue' } },
    { 'Steam Punk', 'Steam Punk', single = true },
}
local RARITY = { { 'Легендарный', '(Легендарн' }, { 'Обычный', '(Обычн', '(Редк' }, { 'Хлам', '(Хлам' } }

local function has(name, list)
    for i = 2, #list do
        if name:find(list[i], 1, true) then return true end
    end
    return false
end

local function addCollections(items, byKey)
    for _, c in ipairs(COLLECTIONS) do
        for rank, r in ipairs(RARITY) do
            for _, color in ipairs(rank == 1 and c.colors or { false }) do
                local found = {}
                for key, it in pairs(items) do
                    local name = it.name or ''
                    local fits
                    if c.single then fits = rank == 1 and not name:find('Запечат', 1, true)
                    else fits = has(name, r) end
                    for _, other in ipairs(color and c.colors or {}) do
                        if other ~= color and name:find(' ' .. other .. ' ', 1, true) then fits = false end
                    end
                    if fits and byKey[key] and has(name, c)
                        and (c[1] ~= 'Полицейский' or not name:find('Самп 2015', 1, true)) then
                        found[#found + 1] = key
                    end
                end
                if #found >= 4 then
                    table.sort(found)
                    local list = {}
                    for i, key in ipairs(found) do list[i] = byKey[key] end
                    local order = 0
                    for _, key in ipairs(found) do order = math.max(order, tonumber(key) or 0) end
                    X.sets[#X.sets + 1] = { name = color and (c[1] .. ' ' .. color) or c[1], rarity = rank,
                        items = list, shared = true, order = order }
                end
            end
        end
    end
end

local function loadShared()
    local data = readBase()
    local byKey = {}
    X.sets = {}
    if data and type(data.items) == 'table' then
        local named = namedByDff()
        local order, used = {}, {}
        for key in pairs(data.items) do order[#order + 1] = key end
        table.sort(order, function(a, b) return (tonumber(a) or math.huge) < (tonumber(b) or math.huge) end)
        for _, key in ipairs(order) do
            local it = data.items[key]
            local model = not it.sa and type(it.dff) == 'string' and named[it.dff:lower()] or it.model
            if type(model) == 'number' and not (it.name or ''):find('Taxguard', 1, true) then
                local img = tostring(it.sa and 1000000 + model or model)
                if used[img] and tonumber(key) then img = tostring(tonumber(key) * 10000000 + tonumber(img)) end
                local bone, side = it.bone or 1, ((it.name or '') .. ' '):match(' ([LR]) ')
                if side == 'L' and bone == 10 then bone = 9 elseif side == 'R' and bone == 9 then bone = 10 end
                used[img] = true
                byKey[key] = img
                acs[img] = { title = it.name or ('Без названия ' .. model), named = true,
                    bone = bone, model = model, sa = it.sa and true or nil,
                    c1 = it.c1, c2 = it.c2, def = isPos(it.def) and it.def or nil, itemId = tonumber(key),
                    dff = it.dff, slot = tonumber(it.slot) }
                for skin, p in pairs(it.skins or {}) do
                    if isPos(p) then
                        skins[skin] = skins[skin] or {}
                        skins[skin][img] = p
                    end
                end
            end
        end
    end
    for id, v in pairs(data and data.skins or {}) do
        if tonumber(id) and type(v) == 'table' and v.name then
            local name = v.name:gsub('%s*%(?Редкость%s*%d+%)?', '')
            baseSkins[id] = name
            X.skinItems[id] = tonumber(v.item)
        end
    end
    for name, set in pairs(data and data.sets or {}) do
        local items = {}
        for _, key in ipairs(set.items or {}) do items[#items + 1] = byKey[key] end
        if #items > 0 then X.sets[#X.sets + 1] = { name = name, items = items, shared = true } end
    end
    if data and type(data.items) == 'table' then addCollections(data.items, byKey) end
    for _, look in ipairs({
        { 'Энерго', '9059 8762 8005 8555 7410 7253 7846 7406 10376 10394 10380' },
        { 'Киберпанк', '8763 7981 9049 7852 8183 8430 6567 6270 9180 9047 9030' },
        { 'Уличный панк', '7728 7835 7725 6313 8080 5446 9033 8985 10590 10593 10587' },
        { 'Фэнтези', '10047 5925 8164 6526 8180 8167 9358 7406 9429 9432 9584' },
    }) do
        local items = {}
        for key in look[2]:gmatch('%d+') do items[#items + 1] = byKey[key] end
        if #items >= 4 then X.sets[#X.sets + 1] = { name = look[1], items = items, shared = true } end
    end
    table.sort(X.sets, function(a, b) return a.name < b.name end)
    local n, m = 0, 0
    for _ in pairs(data and data.items or {}) do n = n + 1 end
    for _ in pairs(data and data.skins or {}) do m = m + 1 end
    X.count = { n, m }
end

local function load()
    mkdir(ROOT) mkdir(MANUAL)
    config = readJson(ROOT .. '\\settings.json') or {}
    config.presets = readJson(ROOT .. '\\presets.json') or config.presets
    for _, k in ipairs({ 'fav', 'bones', 'colors', 'presets', 'speed', 'skinNames', 'cat', 'names', 'custom', 'paint' }) do
        config[k] = config[k] or {}
    end
    for _, skin in ipairs(list(MANUAL .. '\\*')) do
        if skin:match('^%d+$') then
            manual[skin] = {}
            for img in pairs(jsonNames(MANUAL .. '\\' .. skin)) do
                manual[skin][img] = readJson(MANUAL .. '\\' .. skin .. '\\' .. img .. '.json')
            end
        end
    end
    loadShared()
    X.addSetAuras()
    for img, a in pairs(config.custom) do acs[img] = acs[img] or a end
end

local function currentSkin() return tostring(getCharModel(PLAYER_PED)) end

local function info(img)
    local a = acs[img]
    local bone = config and config.bones and config.bones[img]
    local color = config and config.colors and config.colors[img]
    if not a or not (bone or color) then return a end
    local copy = {}
    for k, v in pairs(a) do copy[k] = v end
    copy.bone = bone or a.bone
    if color then copy.c1, copy.c2 = color[1], color[2] end
    return copy
end

local twins = setmetatable({}, { __mode = 'k' })
local function twinKey(a) return tostring(a.model) .. ':' .. tostring(a.bone) .. (a.sa and 's' or '') end

local function serverPos(img, skin)
    local set = skins[skin]
    if not set then return end
    if set[img] then return set[img] end
    local a = acs[img]
    if not a then return end
    local index = twins[set]
    if not index then
        index = {}
        for other, p in pairs(set) do
            local o = acs[other]
            if o then index[twinKey(o)] = p end
        end
        twins[set] = index
    end
    return index[twinKey(a)]
end

local function mineOrServer(img, skin)
    return (manual[skin] and manual[skin][img]) or serverPos(img, skin)
end

local function angle(d) return (d + 180) % 360 - 180 end

local function firstWord(s) return s:match('^%S+') end

local function distance(a, b)
    return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
end

local function predictSlow(img, to)
    local a = info(img)
    if not a then return end
    local best, bestCount, bestSkin = nil, 0, nil
    for from, set in pairs(skins) do
        local base = set[img]
        if from ~= to and base then
            local sum, total, count = {0, 0, 0, 0, 0, 0, 0, 0, 0}, 0, 0
            for other, p in pairs(set) do
                local q = other ~= img and mineOrServer(other, to)
                local o = acs[other]
                if q and o and o.bone == a.bone then
                    local w = 1 / (0.05 + distance(p, base))
                    if firstWord(o.title) == firstWord(a.title) then w = w * 4 end
                    for i = 1, 9 do
                        local d
                        if i >= 7 then
                            d = math.abs(p[i]) > 0.0001 and q[i] / p[i] or 1
                        else
                            d = q[i] - p[i]
                            if i >= 4 then d = angle(d) end
                        end
                        sum[i] = sum[i] + d * w
                    end
                    total, count = total + w, count + 1
                end
            end
            if count > bestCount or not best then
                best, bestCount, bestSkin = {}, count, from
                for i = 1, 9 do
                    if count == 0 then best[i] = base[i]
                    elseif i >= 7 then best[i] = base[i] * sum[i] / total
                    else best[i] = base[i] + sum[i] / total end
                end
            end
        end
    end
    return best, bestCount, bestSkin
end

local predicted = {}
local function predict(img, to)
    local c = predicted
    if c.img ~= img or c.to ~= to or os.clock() - c.at > 2 then
        c.img, c.to, c.at = img, to, os.clock()
        c.best, c.count, c.from = predictSlow(img, to)
    end
    if c.best then return { unpack(c.best) }, c.count, c.from end
end

local function guess(img, skin)
    local bone = info(img) and info(img).bone or 1
    local function collect(set, out)
        for other, p in pairs(set or {}) do
            if other ~= img and acs[other] and acs[other].bone == bone then out[#out + 1] = p end
        end
    end
    local found = {}
    collect(skins[skin], found)
    if #found == 0 then
        for _, set in pairs(skins) do collect(set, found) end
    end
    if #found == 0 then return { 0, 0, 0, 0, 0, 0, 1, 1, 1 } end
    local out = {}
    for i = 1, 9 do
        local column = {}
        for k, p in ipairs(found) do column[k] = p[i] end
        table.sort(column)
        out[i] = column[math.ceil(#column / 2)]
    end
    return out
end

local function autoPos(img, skin)
    local def = acs[img] and acs[img].def
    return serverPos(img, skin) or predict(img, skin) or (def and { unpack(def) }) or guess(img, skin)
end

local function position(img, skin)
    return (manual[skin] and manual[skin][img]) or autoPos(img, skin)
end

local MOVE_LIMIT, SIZE_MIN, SIZE_MAX = 0.5, 0.6, 1.6
local function limit(p, base)
    local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
    for i = 1, 3 do p[i] = clamp(p[i], base[i] - MOVE_LIMIT, base[i] + MOVE_LIMIT) end
    for i = 4, 6 do
        if math.abs(p[i]) > 360 then p[i] = angle(p[i]) end
    end
    for i = 7, 9 do
        local a, b = base[i] * SIZE_MIN, base[i] * SIZE_MAX
        p[i] = clamp(p[i], math.min(a, b), math.max(a, b))
    end
    return p
end

local SLOTS = { 'Над головой', 'Лицо', 'Рука', 'Грудь', 'Плечо', 'Спина',
    'Ботинок левый', 'Ботинок правый', 'Нож / оружие', 'Бронежилет', 'Чемодан', 'Аура' }

local UP = 'АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ'
local DOWN = 'абвгдеёжзийклмнопрстуфхцчшщъыьэюя'
local lowerMap, index = {}, 0
for ch in UP:gmatch('[\208\209][\128-\191]') do
    lowerMap[ch] = DOWN:sub(index * 2 + 1, index * 2 + 2)
    index = index + 1
end
local lower
do
    local seen = {}
    function lower(t)
        local r = seen[t]
        if not r then
            r = t:lower():gsub('[\208\209][\128-\191]', lowerMap)
            seen[t] = r
        end
        return r
    end
end

do
    local ru, en, lat = {}, {}, {}
    local function chars(t) return t:gmatch('[%z\1-\127\194-\244][\128-\191]*') end
    local keys = "qwertyuiop[]asdfghjkl;'zxcvbnm,.`"
    local i = 0
    for ch in chars('йцукенгшщзхъфывапролджэячсмитьбюё') do
        i = i + 1
        ru[keys:sub(i, i)], en[ch] = ch, keys:sub(i, i)
    end
    local names = { 'a', 'b', 'v', 'g', 'd', 'e', 'e', 'zh', 'z', 'i', 'y', 'k', 'l', 'm', 'n', 'o', 'p', 'r',
        's', 't', 'u', 'f', 'h', 'c', 'ch', 'sh', 'sch', '', 'y', '', 'e', 'yu', 'ya' }
    i = 0
    for ch in chars('абвгдеёжзийклмнопрстуфхцчшщъыьэюя') do
        i = i + 1
        lat[ch] = names[i]
    end
    local function swap(t, map)
        local out = {}
        for ch in chars(t) do out[#out + 1] = map[ch] or ch end
        return table.concat(out)
    end
    local latin = {}
    function X.finder(query)
        if query == '' then return function() return true end end
        local a, b = swap(query, ru), swap(query, en)
        return function(t)
            if t:find(query, 1, true) or t:find(a, 1, true) or t:find(b, 1, true) then return true end
            local l = latin[t]
            if not l then l = swap(t, lat) latin[t] = l end
            return l:find(query, 1, true) ~= nil
        end
    end
end

X.gta = {}
for id, model, name in ([==[
1|truth|The Truth
2|maccer|Maccer
3|andre|Andre
4|bbthin|Barry "Big Bear" Thorne [Thin]
5|bb|Barry "Big Bear" Thorne [Big]
6|emmet|Emmet
7|male01|Taxi Driver/Train Driver
8|janitor|Janitor
9|bfori|Normal Ped
10|bfost|Old Woman
11|vbfycrp|Casino croupier
12|bfyri|Rich Woman
13|bfyst|Street Girl
14|bmori|Normal Ped
15|bmost|Mr.Whittaker (RS Haul Owner)
16|bmyap|Airport Ground Worker
17|bmybu|Businessman
18|bmybe|Beach Visitor
19|bmydj|DJ
20|bmyri|Rich Guy (Madd Dogg's Manager)
21|bmycr|Normal Ped
22|bmyst|Normal Ped
23|wmybmx|BMXer
24|wbdyg1|Madd Dogg Bodyguard
25|wbdyg2|Madd Dogg Bodyguard
26|wmybp|Backpacker
27|wmycon|Construction Worker
28|bmydrug|Drug Dealer
29|wmydrug|Drug Dealer
30|hmydrug|Drug Dealer
31|dwfolc|Farm-Town inhabitant
32|dwmolc1|Farm-Town inhabitant
33|dwmolc2|Farm-Town inhabitant
34|dwmylc1|Farm-Town inhabitant
35|hmogar|Gardener
36|wmygol1|Golfer
37|wmygol2|Golfer
38|hfori|Normal Ped
39|hfost|Normal Ped
40|hfyri|Normal Ped
41|hfyst|Normal Ped
42|jethro|Jethro
43|hmori|Normal Ped
44|hmost|Normal Ped
45|hmybe|Beach Visitor
46|hmyri|Normal Ped
47|hmycr|Normal Ped
48|hmyst|Normal Ped
49|omokung|Snakehead (Da Nang)
50|wmymech|Mechanic
51|bmymoun|Mountain Biker
52|wmymoun|Mountain Biker
53|ofori|Unknown
54|ofost|Normal Ped
55|ofyri|Normal Ped
56|ofyst|Normal Ped
57|omori|Oriental Ped
58|omost|Oriental Ped
59|omyri|Normal Ped
60|omyst|Normal Ped
61|wmyplt|Pilot
62|wmopj|Colonel Fuhrberger
63|bfypro|Prostitute
64|hfypro|Prostitute
65|kendl|Kendl Johnson
66|bmypol1|Pool Player
67|bmypol2|Pool Player
68|wmoprea|Priest/Preacher
69|sbfyst|Normal Ped
70|wmosci|Scientist
71|wmysgrd|Security Guard
72|swmyhp1|Hippy
73|swmyhp2|Hippy
75|swfopro|Prostitute
76|wfystew|Stewardess
77|swmotr1|Homeless
78|wmotr1|Homeless
79|bmotr1|Homeless
80|vbmybox|Boxer
81|vwmybox|Boxer
82|vhmyelv|Black Elvis
83|vbmyelv|White Elvis
84|vimyelv|Blue Elvis
85|vwfypro|Prostitute
86|ryder3|Ryder with robbery mask
87|vwfyst1|Stripper
88|wfori|Normal Ped
89|wfost|Normal Ped
90|wfyjg|Jogger
91|wfyri|Rich Woman
92|wfyro|Rollerskater
93|wfyst|Normal Ped
94|wmori|Normal Ped
95|wmost|Normal Ped
96|wmyjg|Jogger
97|wmylg|Lifeguard
98|wmyri|Normal Ped
99|wmyro|Rollerskater
100|wmycr|Biker
101|wmyst|Normal Ped
102|ballas1|Balla
103|ballas2|Balla
104|ballas3|Balla
105|fam1|Grove Street Families
106|fam2|Grove Street Families
107|fam3|Grove Street Families
108|lsv1|Los Santos Vagos
109|lsv2|Los Santos Vagos
110|lsv3|Los Santos Vagos
111|maffa|The Russian Mafia
112|maffb|The Russian Mafia
113|mafboss|The Russian Mafia
114|vla1|Varrios Los Aztecas
115|vla2|Varrios Los Aztecas
116|vla3|Varrios Los Aztecas
117|triada|Triad
118|triadb|Triad
119|sindaco|Johnny Sindacco
120|triboss|Triad Boss
121|dnb1|Da Nang Boy
122|dnb2|Da Nang Boy
123|dnb3|Da Nang Boy
124|vmaff1|The Mafia
125|vmaff2|The Mafia
126|vmaff3|The Mafia
127|vmaff4|The Mafia
128|dnmylc|Farm Inhabitant
129|dnfolc1|Farm Inhabitant
130|dnfolc2|Farm Inhabitant
131|dnfylc|Farm Inhabitant
132|dnmolc1|Farm Inhabitant
133|dnmolc2|Farm Inhabitant
134|sbmotr2|Homeless
135|swmotr2|Homeless
136|sbmytr3|Normal Ped
137|swmotr3|Homeless
138|wfybe|Beach Visitor
139|bfybe|Beach Visitor
140|hfybe|Beach Visitor
141|sofybu|Businesswoman
142|sbmyst|Taxi Driver
143|sbmycr|Crack Maker
144|bmycg|Crack Maker
145|wfycrk|Crack Maker
146|hmycm|Crack Maker
147|wmybu|Businessman
148|bfybu|Businesswoman
149|smokev|Big Smoke Armored
150|wfybu|Businesswoman
151|dwfylc1|Normal Ped
152|wfypro|Prostitute
153|wmyconb|Construction Worker
154|wmybe|Beach Visitor
155|wmypizz|Well Stacked Pizza Worker
156|bmobar|Barber
157|cwfyhb|Hillbilly
158|cwmofr|Farmer
159|cwmohb1|Hillbilly
160|cwmohb2|Hillbilly
161|cwmyfr|Farmer
162|cwmyhb1|Hillbilly
163|bmyboun|Black Bouncer
164|wmyboun|White Bouncer
165|wmomib|White MIB agent
166|bmymib|Black MIB agent
167|wmybell|Cluckin' Bell Worker
168|bmochil|Hotdog/Chilli Dog Vendor
169|sofyri|Normal Ped
170|somyst|Normal Ped
171|vwmybjd|Blackjack Dealer
172|vwfycrp|Casino croupier
173|sfr1|San Fierro Rifa
174|sfr2|San Fierro Rifa
175|sfr3|San Fierro Rifa
176|bmybar|Barber
177|wmybar|Barber
178|wfysex|Whore
179|wmyammo|Ammunation Salesman
180|bmytatt|Tattoo Artist
181|vwmycr|Punk
182|vbmocd|Cab Driver
183|vbmycr|Normal Ped
184|vhmycr|Normal Ped
185|sbmyri|Normal Ped
186|somyri|Normal Ped
187|somybu|Businessman
188|swmyst|Normal Ped
189|wmyva|Valet
190|copgrl3|Barbara Schternvart
191|gungrl3|Helena Wankstein
192|mecgrl3|Michelle Cannes
193|nurgrl3|Katie Zhan
194|crogrl3|Millie Perkins
195|gangrl3|Denise Robinson
196|cwfofr|Farm-Town inhabitant
197|cwfohb|Hillbilly
198|cwfyfr1|Farm-Town inhabitant
199|cwfyfr2|Farm-Town inhabitant
200|cwmyhb2|Hillbilly
201|dwfylc2|Farmer
202|dwmylc2|Farmer
203|omykara|Karate Teacher
204|wmykara|Karate Teacher
205|wfyburg|Burger Shot Cashier
206|vwmycd|Cab Driver
207|vhfypro|Prostitute
208|suzie|Su Xi Mu (Suzie)
209|omonood|Oriental Noodle stand vendor
210|omoboat|Oriental Boating School Instructor
211|wfyclot|Clothes shop staff
212|vwmotr1|Homeless
213|vwmotr2|Weird old man
214|vwfywai|Waitress (Maria Latore)
215|sbfori|Normal Ped
216|swfyri|Normal Ped
217|wmyclot|Clothes shop staff
218|sbfost|Normal Ped
219|sbfyri|Rich Woman
220|sbmocd|Cab Driver
221|sbmori|Normal Ped
222|sbmost|Normal Ped
223|shmycr|Normal Ped
224|sofori|Normal Ped
225|sofost|Normal Ped
226|sofyst|Normal Ped
227|somobu|Oriental Businessman
228|somori|Oriental Ped
229|somost|Oriental Ped
230|swmotr5|Homeless
231|swfori|Normal Ped
232|swfost|Normal Ped
233|swfyst|Normal Ped
234|swmocd|Cab Driver
235|swmori|Normal Ped
236|swmost|Normal Ped
237|shfypro|Prostitute
238|sbfypro|Prostitute
239|swmotr4|Homeless
240|swmyri|The D.A
241|smyst|Afro-American
242|smyst2|Mexican
243|sfypro|Prostitute
244|vbfyst2|Stripper
245|vbfypro|Prostitute
246|vhfyst3|Stripper
247|bikera|Biker
248|bikerb|Biker
249|bmypimp|Pimp
250|swmycr|Normal Ped
251|wfylg|Lifeguard
252|wmyva2|Naked Valet
253|bmosec|Bus Driver
254|bikdrug|Biker Drug Dealer
255|wmych|Chauffeur (Limo Driver)
256|sbfystr|Stripper
257|swfystr|Stripper
258|heck1|Heckler
259|heck2|Heckler
260|bmycon|Construction Worker
261|wmycd1|Cab driver
262|bmocd|Cab driver
263|vwfywa2|Normal Ped
264|wmoice|Clown (Ice-cream Van Driver)
265|tenpen|Officer Frank Tenpenny (Corrupt Cop)
266|pulaski|Officer Eddie Pulaski (Corrupt Cop)
267|hern|Officer Jimmy Hernandez
268|dwayne|Dwaine/Dwayne
269|smoke|Melvin "Big Smoke" Harris (Mission)
270|sweet|Sean 'Sweet' Johnson
271|ryder|Lance 'Ryder' Wilson
272|forelli|Mafia Boss
273|tbone|T-Bone Mendez
274|laemt1|Paramedic (Emergency Medical Technician)
275|lvemt1|Paramedic (Emergency Medical Technician)
276|sfemt1|Paramedic (Emergency Medical Technician)
277|lafd1|Firefighter
278|lvfd1|Firefighter
279|sffd1|Firefighter
280|lapd1|Los Santos Police Officer
281|sfpd1|San Fierro Police Officer
282|lvpd1|Las Venturas Police Officer
283|csher|County Sheriff
284|lapdm1|LSPD Motorbike Cop
285|swat|S.W.A.T Special Forces
286|fbi|FBI Agent
287|army|San Andreas Army Soldier
288|dsher|Desert Sheriff
289|zero|Zero
290|rose|Ken Rosenberg
291|paul|Kent Paul
292|cesar|Cesar Vialpando
293|ogloc|Jeffery "OG Loc" Martin/Cross
294|wuzimu|Wu Zi Mu (Woozie)
295|torino|Michael Toreno (Mike)
296|jizzy|Jizzy B.
297|maddogg|Madd Dogg
298|cat|Catalina
299|claude|Claude Speed
300|lapdna|Los Santos Police Officer (Without gun holster)
301|sfpdna|San Fierro Police Officer (Without gun holster)
302|lvpdna|Las Venturas Police Officer (Without gun holster)
303|lapdpc|Los Santos Police Officer (Without uniform)
304|lapdpd|Los Santos Police Officer (Without uniform)
305|lvpdpc|Las Venturas Police Officer (Without uniform)
306|wfyclpd|Los Santos Police Officer
307|vbfycpd|San Fierro Police Officer
308|wfyclem|San Fierro Paramedic (Emergency Medical Technician)
309|wfycllv|Las Venturas Police Officer
310|csherna|Country Sheriff (Without hat)
311|dsherna|Desert Sheriff (Without hat)
]==]):gmatch('(%d+)|([^|\r\n]*)|([^\r\n]*)') do
    X.gta[tonumber(id)] = { name = name, model = model }
end

local FIRST_WORDS = {
    { 10, 'бронежилет' }, { 11, 'чемодан', 'сумка', 'барсетк', 'котелок' },
    { 7, 'ботин', 'обувь', 'туфл', 'сапог', 'коньки', 'кроссов' },
}
local OTHER_WORDS = {
    { 2, 'маска', 'очки', 'борода', 'бандана' }, { 1, 'шлем', 'шляп', 'шапк', 'кепк', 'нимб', 'каска', 'корона', 'наушник', 'рога' },
    { 5, 'плеч', 'попуга' }, { 6, 'плащ', 'рюкзак', 'крыл', 'спин' },
    { 3, 'рука', 'руку', 'часы', 'перчатк', 'браслет', 'наруч' }, { 4, 'чёкер', 'чокер', 'ожерелье', 'сердце', 'грудь' },
}
local function byWords(text, groups)
    for _, group in ipairs(groups) do
        for i = 2, #group do
            if text:find(group[i], 1, true) then return group[1] end
        end
    end
end

local SLOT_BY_BONE = { 6, 1, 3, 3, 3, 3, 9, 9, 7, 8, 8, 7, 3, 3, 5, 5, 4, 2 }

local function slotFor(title, baseSlot, bone)
    local text = lower(title)
    if baseSlot then return baseSlot + 1 end
    local found = byWords(text, FIRST_WORDS)
    if found == 7 and text:find('прав', 1, true) then return 8 end
    return found or byWords(text, OTHER_WORDS)
        or SLOT_BY_BONE[bone] or 6
end

local catOf
do
    local seen = {}
    local function isAura(a, title)
        local key = title .. '\0' .. (a.dff or '')
        local r = seen[key]
        if r == nil then
            local text = ' ' .. lower(title) .. ' ' .. (a.dff or ''):lower()
            r = text:find(' аура', 1, true) ~= nil or text:find('aura', 1, true) ~= nil
            seen[key] = r
        end
        return r
    end

    local function itemSlot(a, title)
        if not icons_ok or not icons.slot then return end
        return icons.slot(a.itemId or (title and icons.idByName(title)))
    end

    function catOf(img)
        if config.cat[img] then return config.cat[img] end
        local a = info(img)
        local title = utf(a.title)
        if isAura(a, title) then return 12 end
        local slot = a.slot or itemSlot(a, title)
        if slot then return slot end
        return slotFor(title, nil, a.bone)
    end
end

local function myId()
    local ok, id = sampGetPlayerIdByCharHandle(PLAYER_PED)
    return ok and id or -1
end

local function mark(key) echo[key] = os.clock() + 1 end

local function isOwn(key)
    local untilTime = echo[key]
    echo[key] = nil
    return isEmulating or (untilTime ~= nil and os.clock() < untilTime)
end

local function attachKey(sa, slot, on, model, bone)
    return (sa and 'sa' or 'arz') .. slot .. ':' .. (on and (model .. ':' .. bone) or 'off')
end

X.series = {
    [1101] = { pattern = '^farmerwinter%d*_body$', base = 'farmerwinter_body', num = 'farmerwinter%02d_body' },
    [1106] = { pattern = '^f_hikny%d*_body$', base = 'f_hikny00_body', num = 'f_hikny%02d_body' },
}

do
    local TX = { Red = 0, Cyan = 1, Yellow = 2, Green = 3, Purple = 4, Blue = 5 }
    local state = {}
    local function str(bs, text)
        raknetBitStreamWriteInt8(bs, #text)
        raknetBitStreamWriteString(bs, text)
    end
    local function paint(slot, txd, name)
        local bs = raknetNewBitStream()
        raknetBitStreamWriteInt8(bs, 194 - 256)
        raknetBitStreamWriteInt16(bs, myId())
        raknetBitStreamWriteInt8(bs, slot)
        raknetBitStreamWriteInt16(bs, 0)
        str(bs, txd or 'none')
        str(bs, name or 'none')
        raknetBitStreamWriteInt32(bs, name and 0 or 0x00FFFFFF)
        isEmulating = true
        pcall(raknetEmulPacketReceiveBitStream, 220, bs)
        isEmulating = false
        raknetDeleteBitStream(bs)
    end
    function X.colorStep()
        if config.off then state = {} return end
        for slot = 0, 10 do
            local w = worn[slot]
            local a = w and acs[w.img]
            local n = a and a.title and TX[a.title:match('CRIMSON HEARTH (%a+)') or '']
            local dff = n and n > 0 and a.dff
            local txd = dff and dff:match('^(obj%d+)')
            local st = state[slot]
            if txd then
                local key, now = dff .. n, os.clock()
                if not st or st.key ~= key then
                    state[slot] = { key = key, at = now, again = true }
                    paint(slot, txd, dff .. '_tx' .. n)
                elseif now - st.at > (st.again and 1 or 5) then
                    st.at, st.again = now, false
                    paint(slot, txd, dff .. '_tx' .. n)
                end
            elseif st then
                paint(slot)
                state[slot] = nil
            end
        end
    end
end

local function send(sa, slot, a, p)
    local bs = raknetNewBitStream()
    if not sa then raknetBitStreamWriteInt8(bs, 155 - 256) end
    raknetBitStreamWriteInt16(bs, myId())
    raknetBitStreamWriteInt32(bs, slot)
    raknetBitStreamWriteBool(bs, a ~= nil)
    if a then
        raknetBitStreamWriteInt32(bs, sa and a.model or a.bone)
        raknetBitStreamWriteInt32(bs, sa and a.bone or a.model)
        for i = 1, 9 do raknetBitStreamWriteFloat(bs, p[i]) end
        raknetBitStreamWriteInt32(bs, a.c1 or 0)
        raknetBitStreamWriteInt32(bs, a.c2 or 0)
    end
    mark(attachKey(sa, slot, a ~= nil, a and a.model, a and a.bone))
    isEmulating = true
    if sa then
        pcall(raknetEmulRpcReceiveBitStream, 113, bs)
    else
        pcall(raknetEmulPacketReceiveBitStream, 220, bs)
    end
    isEmulating = false
    raknetDeleteBitStream(bs)
end

local function emulate(slot, a, p, sa)
    if a then sa = a.sa end
    if a and sa and a.model >= 25000 then
        a = { model = a.model - 25000, bone = a.bone, c1 = a.c1, c2 = a.c2 }
        sa = nil
    end
    send(sa, slot, a, p)
end

local function remove(slot)
    local w = worn[slot]
    if not active then return end
    local a = w and acs[w.img]
    emulate(slot, nil, nil, a and a.sa and a.model < 25000)
end

local function show(slot, img)
    if worn[slot] and worn[slot].off then return end
    if active then emulate(slot, info(img), position(img, currentSkin())) end
end

X.frirHold = 1.5
function X.auraStep()
    if not active or not X.frirModel then return end
    for slot, w in pairs(worn) do
        local a = acs[w.img]
        if a and a.model == X.frirModel and w.cat == 12 then
            local run = getCharSpeed(PLAYER_PED) > (w.off and 3 or 2.5)
            if run then
                w.stopAt = nil
                if w.off then
                    w.off = nil
                    show(slot, w.img)
                end
            elseif not w.off then
                w.stopAt = w.stopAt or os.clock()
                if os.clock() - w.stopAt >= X.frirHold then
                    remove(slot)
                    w.off, w.stopAt = true, nil
                end
            end
        end
    end
end

local function showAll()
    for slot, w in pairs(worn) do show(slot, w.img) end
end

local function refresh()
    local want = next(worn) ~= nil and not config.off
        and not (config.hideInCar ~= false and isCharInAnyCar(PLAYER_PED))
    if want == active then return end
    if want then
        active = true
        for _, s in pairs(serverAtt) do send(s.sa, s.slot, nil) end
        showAll()
    else
        for slot in pairs(worn) do remove(slot) end
        active = false
        for _, s in pairs(serverAtt) do send(s.sa, s.slot, s, s.pos) end
    end
end

local function slotOf(img)
    for s, w in pairs(worn) do
        if w.img == img then return s end
    end
end

local CLIENT_MAX = 11

local function freeSlot(sa)
    for s = 9, 0, -1 do
        if not worn[s] then return s end
    end
    for extra = 10, CLIENT_MAX do
        if not worn[extra] then
            if not sa then return extra end
            for s = 9, 0, -1 do
                local w = worn[s]
                if not acs[w.img].sa then
                    remove(s)
                    worn[s], worn[extra] = nil, w
                    show(extra, w.img)
                    return s
                end
            end
        end
    end
end

local function inCat(cat)
    for _, w in pairs(worn) do
        if w.cat == cat then return w end
    end
end

local function wear(img)
    local slot = slotOf(img)
    if slot then return show(slot, img) end
    local cat = catOf(img)
    if cat == 7 and not config.cat[img] and inCat(7) and not inCat(8) then cat = 8 end
    for s, w in pairs(worn) do
        if w.cat == cat then
            remove(s)
            worn[s] = nil
        end
    end
    slot = freeSlot(acs[img].sa)
    if not slot then return X.notify('больше эту вещь надеть некуда, сними что-нибудь') end
    worn[slot] = { img = img, cat = cat }
    if active then show(slot, img) else refresh() end
end

local function takeOff(img)
    for slot, w in pairs(worn) do
        if not img or img == w.img then
            remove(slot)
            worn[slot] = nil
        end
    end
    refresh()
end

local iconIds = {}
local function reloadBase(quiet)
    X.listRev = (X.listRev or 0) + 1
    for k in pairs(acs) do acs[k] = nil end
    for k in pairs(skins) do skins[k] = nil end
    for k in pairs(baseSkins) do baseSkins[k] = nil end
    for k in pairs(X.skinItems) do X.skinItems[k] = nil end
    iconIds = {}
    loadShared()
    X.addSetAuras()
    for img, a in pairs(config.custom) do acs[img] = acs[img] or a end
    for slot, w in pairs(worn) do
        if not acs[w.img] then
            remove(slot)
            worn[slot] = nil
        end
    end
    local again = {}
    for cat = 1, #SLOTS do
        for slot, w in pairs(worn) do
            if w.cat == cat then again[#again + 1] = { slot = slot, img = w.img } end
        end
    end
    local moved = false
    for _, e in ipairs(again) do
        if worn[e.slot] and catOf(e.img) ~= worn[e.slot].cat then moved = true end
    end
    if moved then
        for slot in pairs(worn) do
            remove(slot)
            worn[slot] = nil
        end
        for _, e in ipairs(again) do wear(e.img) end
    end
    refresh()
    showAll()
    local n = 0
    for _ in pairs(acs) do n = n + 1 end
    if not quiet then chat('база перечитана, вещей: ' .. n) end
end

local function skinExists(id)
    if id <= 0 or (id >= 400 and id <= 611) then return false end
    local ok, has = pcall(isModelInCdimage, id)
    return ok and has
end

local function sendSkin(id)
    local bs = raknetNewBitStream()
    raknetBitStreamWriteInt32(bs, myId())
    raknetBitStreamWriteInt32(bs, id)
    mark('skin' .. id)
    isEmulating = true
    pcall(raknetEmulRpcReceiveBitStream, 153, bs)
    isEmulating = false
    raknetDeleteBitStream(bs)
end

local pending = nil
local swap = {}

local function canSwap()
    if not doesCharExist(PLAYER_PED) then return false end
    if isCharInAnyCar(PLAYER_PED) then return true end
    if isCharInAir(PLAYER_PED) or isButtonPressed(PLAYER_HANDLE, 14) then return false end
    for _, name in ipairs({ 'JUMP_launch', 'JUMP_launch_R', 'JUMP_glide', 'JUMP_land', 'FALL_glide',
        'FALL_fall', 'FALL_land', 'FALL_collapse', 'CLIMB_jump', 'CLIMB_idle', 'CLIMB_Pull', 'CLIMB_Stand' }) do
        if isCharPlayingAnim(PLAYER_PED, name) then return false end
    end
    return true
end

local function swapStep()
    local id = swap.id
    if not id then return end
    if id ~= 0 and not hasModelLoaded(id) and os.clock() - swap.at < 3 then
        requestModel(id)
        return
    end
    if not canSwap() then return end
    swap.id = nil
    if getCharModel(PLAYER_PED) ~= id then sendSkin(id) end
    if not swap.restore then pending = { id = id, at = os.clock() + 0.8 } end
    wait(0)
    if id ~= 0 then markModelAsNoLongerNeeded(id) end
    if getCharModel(PLAYER_PED) == id then
        swap.shown = id
        if active then showAll() end
    end
end

local function queueSkin(id, restore)
    swap.id, swap.restore, swap.at = id, restore, os.clock()
    pending = nil
end

local function setSkin(id)
    if not skinExists(id) then return X.notify('скина с номером ' .. id .. ' в игре нет') end
    if not config.skin and not swap.id then config.realSkin = getCharModel(PLAYER_PED) end
    config.skin = id
    queueSkin(id)
end

local function restoreSkin()
    local own = config.realSkin
    config.skin, pending, swap.id = nil, nil, nil
    if own then queueSkin(own, true) end
end

local function onServerSkin(bs)
    if raknetBitStreamReadInt32(bs) ~= myId() then return end
    local id = raknetBitStreamReadInt32(bs)
    if not isOwn('skin' .. id) then config.realSkin = id end
end

local lost, tries = 0, 0
local function watchSkin()
    local now = getCharModel(PLAYER_PED)
    if pending and os.clock() > pending.at then
        local asked = pending.id
        if now ~= asked then
            restoreSkin()
            X.notify('номер ' .. asked .. ' не подошёл, вернул твой скин')
        end
        pending, tries = nil, 0
        saveSettings()
    end
    lost = (config.skin and not pending and not swap.id and now == config.realSkin and now ~= config.skin) and lost + 1 or 0
    if lost >= 10 and tries < 3 and sampIsLocalPlayerSpawned() then
        lost, tries = 0, tries + 1
        queueSkin(config.skin)
    elseif config.skin and now == config.skin then
        tries = 0
    end
end

do
    local ffi = require('ffi')
    local findTexture = ffi.cast('void* (__cdecl*)(void*, const char*)', 0x7F39F0)
    local setTexture = ffi.cast('void* (__cdecl*)(void*, void*)', 0x74DBC0)
    local function ptr(address) return ffi.cast('uint32_t*', address)[0] end
    local original = {}
    local cacheSkin, cacheList, cacheAt = nil, {}, 0

    local function materials(fn)
        if not doesCharExist(PLAYER_PED) then return end
        local clump = ptr(getCharPointer(PLAYER_PED) + 0x18)
        if clump == 0 then return end
        local head = clump + 8
        local link, parts = ptr(head), 0
        while link ~= 0 and link ~= head and parts < 64 do
            local geometry = ptr(link - 0x40 + 0x18)
            if geometry ~= 0 then
                local lst, count = ptr(geometry + 0x20), ptr(geometry + 0x24)
                if lst ~= 0 and count < 128 then
                    for i = 0, count - 1 do
                        local material = ptr(lst + i * 4)
                        local texture = material ~= 0 and ptr(material) or 0
                        if texture ~= 0 then
                            local name = ffi.string(ffi.cast('const char*', texture + 16), 32):match('^[^%z]*')
                            local base, number = name:match('^(.-)(%d+)$')
                            if base and base ~= '' then
                                fn(material, texture, base, tonumber(number))
                            elseif name ~= '' then
                                fn(material, texture, name, 1)
                            end
                        end
                    end
                end
            end
            link, parts = ptr(link), parts + 1
        end
    end

    local findColor
    local function find(texture, name)
        local dict = ptr(texture + 4)
        if dict == 0 then return end
        local found = findTexture(ffi.cast('void*', dict), name)
        if found ~= nil then return found end
    end

    function findColor(texture, base, n)
        return find(texture, base .. n) or (n == 1 and find(texture, base)) or nil
    end

    function X.parts()
        local skin = getCharModel(PLAYER_PED)
        if not COLOR_SKINS[skin] then return {} end
        if skin == cacheSkin and os.clock() - cacheAt < 1 then return cacheList end
        local out, seen = {}, {}
        materials(function(_, texture, base, number)
            if seen[base] then return end
            seen[base] = true
            local colors = {}
            for i = 1, 16 do
                if findColor(texture, base, i) then colors[#colors + 1] = i end
            end
            if #colors > 1 then
                local short_ = base:match('_([^_]+)$') or base
                out[#out + 1] = { base = base, label = X.labels[base] or X.labels[short_] or short_, colors = colors, now = number }
            end
        end)
        cacheSkin, cacheList, cacheAt = skin, out, os.clock()
        return out
    end

    local function put(skin, wanted)
        if not COLOR_SKINS[tonumber(skin)] then return end
        local keep = original[skin] or {}
        original[skin] = keep
        materials(function(material, texture, base, number)
            local n = wanted[base]
            if n and n ~= number then
                local new = findColor(texture, base, n)
                if new then
                    keep[base] = keep[base] or number
                    setTexture(ffi.cast('void*', material), new)
                    cacheAt = 0
                end
            end
        end)
    end

    function X.choose(base, n)
        local skin = tostring(getCharModel(PLAYER_PED))
        config.paint[skin] = config.paint[skin] or {}
        config.paint[skin][base] = n
        saveSettings()
        X.paintDirty = true
    end

    function X.reset()
        local skin = tostring(getCharModel(PLAYER_PED))
        local wanted = {}
        for _, p in ipairs(X.parts()) do wanted[p.base] = p.colors[1] end
        config.paint[skin] = wanted
        put(skin, wanted)
        saveSettings()
    end

    function X.apply()
        local skin = tostring(getCharModel(PLAYER_PED))
        if config.paint[skin] then put(skin, config.paint[skin]) end
    end

    local paintKey, paintAt = nil, 0
    function X.paintStep()
        if not doesCharExist(PLAYER_PED) then return end
        local key = getCharModel(PLAYER_PED) .. ':' .. ptr(getCharPointer(PLAYER_PED) + 0x18)
        if X.paintDirty or key ~= paintKey or os.clock() - paintAt > 3 then
            paintKey, paintAt, X.paintDirty = key, os.clock(), false
            X.apply()
        end
    end

    local told = nil
    function X.seriesStep()
        local skin = not config.off and config.skin
        local info = skin and X.series[skin]
        if not info or not doesCharExist(PLAYER_PED) or getCharModel(PLAYER_PED) ~= skin then return end
        local n = config.series and config.series[tostring(skin)] or 0
        local want = n == 0 and info.base or info.num:format(n)
        materials(function(material, texture)
            local name = ffi.string(ffi.cast('const char*', texture + 16), 32):match('^[^%z]*')
            if not name:lower():match(info.pattern) then return end
            if name:lower() == want then return end
            local new = find(texture, want)
            if new then
                setTexture(ffi.cast('void*', material), new)
            elseif told ~= want then
                told = want
                X.notify('нет текстуры ' .. want .. ' у этого скина')
            end
        end)
    end

    function X.restore()
        local skin = tostring(getCharModel(PLAYER_PED))
        if original[skin] then put(skin, original[skin]) end
    end
end

do
    local flat = { -0.025, 0.035, -0.985, 0.5, -90.0, -90.0 }
    X.floors = {
        { 15995, 'Стандартная +13' }, { 11776, 'RedDevil' }, { 14238, 'Баланса' },
        { 14239, 'Совета' }, { 14240, 'Запретов' },
        { 14047, 'Заточка +14', { 0, 0, -0.125, 0, 90.0, 0 } },
    }
    local byModel = {}
    for _, f in ipairs(X.floors) do
        f[3] = f[3] or flat
        byModel[f[1]] = f
    end

    local SETS = {
        { 'obj89_lichaura', 'Лич' }, { 'obj89_whichaura', 'Ведьма' }, { 'obj90_bearaura', 'Медведь' },
        { 'obj90_frirenaura', 'Фрирен' }, { 'obj92_caura', 'Death Match' }, { 'obj92_aaura', 'Triple War' },
        { 'obj92_wizaura', 'Магическая' }, { 'obj94_gangaura', 'Гангстерская' }, { 'obj94_jaura', 'Японская' },
        { 'obj94_illaura', 'Иллюминат' }, { 'obj96_aurap', 'Панк чёрный' }, { 'obj96_auraa', 'Панк розовый' },
        { 'obj96_spaura', 'Steam Punk' }, { 'obj100_magaura', 'Ледяной маг' }, { 'obj98_auran', 'Всадник' }, { 'obj89_flesh2', 'Берсерк' }, { 'obj89_flesh3', 'Друид' },
        { 'obj100_aurasteam', 'Crimson Hearth' },
    }
    function X.addSetAuras()
        local named = namedByDff()
        for _, a in ipairs(SETS) do
            local model = named[a[1]]
            local img = model and tostring(model)
            if img and not acs[img] then
                acs[img] = { title = 'Аура: ' .. a[2], named = true, bone = 1, model = model, dff = a[1], slot = 12 }
            elseif img and acs[img].title:lower():find(a[1], 1, true) then
                acs[img].title, acs[img].slot = 'Аура: ' .. a[2], 12
            end
        end
        for _, pair in ipairs({ { 'obj89_flesh2', 'Чёрный мечник' }, { 'obj89_flesh3', 'Друид' },
            { 'obj100_aurasteam', 'Crimson Hearth' }, { 'obj100_magaura', 'Ледяной маг' },
            { 'obj96_spaura', 'Steam Punk' } }) do
            local model = named[pair[1]]
            for _, set in ipairs(model and X.sets or {}) do
                if (set.name:match('^Crimson Hearth') or set.name) == pair[2] and set.rarity == 1 then
                    local items = {}
                    for _, img in ipairs(set.items) do
                        if not (acs[img] and acs[img].model == model) then items[#items + 1] = img end
                    end
                    items[#items + 1] = tostring(model)
                    set.items = items
                end
            end
        end
        local bear, frir = named['obj90_bearaura'], named['obj90_frirenaura']
        X.frirModel = frir
        if not frir then return end
        for _, set in ipairs(X.sets or {}) do
            if set.name == 'Медведь' and set.rarity == 1 then
                local items = {}
                for _, img in ipairs(set.items) do
                    local m = acs[img] and acs[img].model
                    if m ~= bear and m ~= frir then items[#items + 1] = img end
                end
                items[#items + 1] = tostring(frir)
                set.items = items
            end
        end
    end

    local obj, objModel, attachedAt = nil, nil, 0
    local server = {}
    local hidden = {}

    function X.floorDelete()
        if obj and doesObjectExist(obj) then deleteObject(obj) end
        if objModel then markModelAsNoLongerNeeded(objModel) end
        obj, objModel = nil, nil
    end

    local function serverVisible(hide)
        for id in pairs(server) do
            local h = sampGetObjectHandleBySampId(id)
            if h and h ~= -1 and doesObjectExist(h) and byModel[getObjectModel(h)] then
                if hide then
                    setObjectVisible(h, false)
                    hidden[id] = true
                elseif hidden[id] then
                    setObjectVisible(h, true)
                    hidden[id] = nil
                end
            end
        end
    end
    X.floorShowServer = function() serverVisible(false) end

    function X.floorStep()
        local f = byModel[config.floor]
        local want = f and not config.off and sampIsLocalPlayerSpawned()
            and not (config.hideInCar ~= false and isCharInAnyCar(PLAYER_PED))
        serverVisible(f ~= nil and not config.off)
        if not want then return X.floorDelete() end
        local model = f[1]
        if objModel and objModel ~= model then X.floorDelete() end
        if not obj or not doesObjectExist(obj) then
            if not isModelInCdimage(model) then
                config.floor = nil
                return X.notify('этой ауры нет в файлах игры')
            end
            objModel = model
            if not hasModelLoaded(model) then return requestModel(model) end
            local x, y, z = getCharCoordinates(PLAYER_PED)
            obj = createObject(model, x, y, z - 1)
            setObjectCollision(obj, false)
            attachedAt = 0
        end
        if os.clock() - attachedAt > 1 then
            attachedAt = os.clock()
            local p = f[3]
            local dz = f[1] == 14047 and 0 or (config.floorZ or 0)
            pcall(setObjectAreaVisible, obj, getCharActiveInterior(PLAYER_PED))
            attachObjectToChar(obj, PLAYER_PED, p[1], p[2], p[3] + dz, p[4], p[5], p[6])
        end
    end

    function X.floorSet(model)
        config.floor = model
        saveSettings()
        attachedAt = 0
    end

    function X.floorHeight(step)
        config.floorZ = math.max(-0.07, math.min(0.19, (config.floorZ or 0) + step))
        saveSettings()
        attachedAt = 0
    end

    function X.floorRpc(id, bs)
        if id == 139 then server, hidden = {}, {} return end
        if id ~= 75 and id ~= 47 then return end
        raknetBitStreamResetReadPointer(bs)
        local objectId = raknetBitStreamReadInt16(bs)
        if id == 47 then
            server[objectId], hidden[objectId] = nil, nil
        else
            server[objectId] = raknetBitStreamReadInt16(bs) == myId() or nil
        end
        raknetBitStreamResetReadPointer(bs)
    end
end

local function readAttach(bs, sa)
    if raknetBitStreamReadInt16(bs) ~= myId() then return end
    local slot = raknetBitStreamReadInt32(bs)
    local on = raknetBitStreamReadBool(bs)
    local key = (sa and 'sa' or 'arz') .. slot
    if not on then
        if isOwn(attachKey(sa, slot, false)) then return end
        serverAtt[key] = nil
    else
        local first = raknetBitStreamReadInt32(bs)
        local second = raknetBitStreamReadInt32(bs)
        local model, bone = first, second
        if not sa then model, bone = second, first end
        if isOwn(attachKey(sa, slot, true, model, bone)) then return end
        local pos = {}
        for i = 1, 9 do pos[i] = raknetBitStreamReadFloat(bs) end
        local c1, c2 = 0, 0
        if raknetBitStreamGetNumberOfUnreadBits(bs) >= 64 then
            c1, c2 = raknetBitStreamReadInt32(bs), raknetBitStreamReadInt32(bs)
        end
        serverAtt[key] = { sa = sa, slot = slot, model = model, bone = bone, pos = pos, c1 = c1, c2 = c2 }
    end
    if active then return false end
end

function onReceivePacket(id, bs)
    if id ~= 220 then return end
    raknetBitStreamResetReadPointer(bs)
    raknetBitStreamIgnoreBits(bs, 8)
    local result
    if raknetBitStreamReadInt8(bs) % 256 == 155 then result = readAttach(bs) end
    raknetBitStreamResetReadPointer(bs)
    return result
end

function onReceiveRpc(id, bs)
    X.floorRpc(id, bs)
    if id == 139 then
        serverAtt = {}
        return
    end
    if id ~= 153 and id ~= 113 then return end
    raknetBitStreamResetReadPointer(bs)
    local result
    if id == 113 then
        result = readAttach(bs, true)
    elseif config then
        onServerSkin(bs)
    end
    raknetBitStreamResetReadPointer(bs)
    return result
end

local function saveConfig()
    X.listRev = (X.listRev or 0) + 1
    config.fav = config.fav or {}
    config.worn = {}
    for cat = 1, #SLOTS do
        local w = inCat(cat)
        if w then config.worn[#config.worn + 1] = w.img end
    end
    saveSettings()
end

local function toggle(img)
    if slotOf(img) then takeOff(img) else wear(img) end
    saveConfig()
end

local function wornList()
    local t = {}
    for cat = 1, #SLOTS do
        local w = inCat(cat)
        if w then t[#t + 1] = w.img end
    end
    return t
end

local function wearSet(items)
    takeOff()
    for pass = 1, 2 do
        for _, img in ipairs(items) do
            if acs[img] and (catOf(img) == 12) == (pass == 2) then wear(img) end
        end
    end
    saveConfig()
end

local DIGITS = '0123456789abcdefghijklmnopqrstuvwxyz'
local function to36(n)
    local sign, out = n < 0 and '-' or '', ''
    n = math.abs(n)
    repeat
        local d = n % 36
        out = DIGITS:sub(d + 1, d + 1) .. out
        n = math.floor(n / 36)
    until n == 0
    return sign .. out
end

local function makeCode(items)
    local out = {}
    for _, img in ipairs(items) do
        local a = info(img)
        if a then
            local row = a.itemId and to36(a.itemId) or (a.sa and 's' or 'm') .. '_' .. to36(a.model)
            local c = config.colors[img]
            local c1, c2 = c and c[1] or a.c1 or 0, c and c[2] or a.c2 or 0
            if c1 ~= 0 or c2 ~= 0 then row = row .. ',' .. to36(c1) .. ',' .. to36(c2) end
            out[#out + 1] = row
        end
    end
    if #out > 0 then return 'FR:' .. table.concat(out, '.'), #out end
end

local function readIds(body)
    local byId = {}
    for img, a in pairs(acs) do
        if a.itemId then byId[a.itemId] = img end
    end
    local got = {}
    for row in body:gmatch('[^%.]+') do
        local v = {}
        for x in row:gmatch('[^,]+') do v[#v + 1] = x end
        local kind, model = (v[1] or ''):match('^([ms])_(%w+)$')
        local img
        if kind then
            local n = tonumber(model, 36)
            img = n and tostring(kind == 's' and 1000000 + n or n)
        else
            img = byId[tonumber(v[1] or '', 36) or -1]
        end
        if img and acs[img] and #got < 11 then
            local c1, c2 = tonumber(v[2] or '0', 36) or 0, tonumber(v[3] or '0', 36) or 0
            if math.abs(c1) <= 4294967295 and math.abs(c2) <= 4294967295 then
                config.colors[img] = (c1 ~= 0 or c2 ~= 0) and { c1, c2 } or nil
            end
            got[#got + 1] = img
        end
    end
    if #got > 0 then return got end
end

local function whole(v, lo, hi)
    return type(v) == 'number' and v % 1 == 0 and v >= lo and v <= hi
end

local function goodItem(it)
    if type(it) ~= 'table' or type(it.pos) ~= 'table' or type(it.title) ~= 'string' then return false end
    if #it.title > 120 or not whole(it.model, 0, 100000) or not whole(it.bone, 1, 18) then return false end
    for i = 1, 9 do
        local v = it.pos[i]
        local limit = i <= 3 and 3 or i <= 6 and 1000 or 10
        if type(v) ~= 'number' or not (v >= -limit and v <= limit) then return false end
    end
    return true
end

local function shortCode(body)
    local items = {}
    for row in body:gmatch('[^;]+') do
        local v = {}
        for x in row:gmatch('[^,]+') do v[#v + 1] = x end
        local model, sa = (v[1] or ''):match('^(%d+)(s?)$')
        if model and #v == 13 then
            local pos = {}
            for k = 1, 9 do pos[k] = tonumber(v[k + 4]) end
            items[#items + 1] = { title = 'Модель ' .. model, model = tonumber(model), sa = sa == 's',
                bone = tonumber(v[2]), c1 = tonumber(v[3]), c2 = tonumber(v[4]), pos = pos }
        end
    end
    return { items = items }
end

local function readCode(text)
    local ids = text and text:match('^%s*FR:([%w_%.,%-]+)%s*$')
    if ids then return readIds(ids) end
    local short = text and text:match('^%s*FRM2:([%w%.,;%-]+)%s*$')
    local body = text and (text:match('^%s*FRM1(%b{})%s*$'))
    if not short and not body then return end
    local ok, data = pcall(short and shortCode or decodeJson, short or body)
    if not ok or type(data) ~= 'table' or type(data.items) ~= 'table' then return end
    local skin, got = currentSkin(), {}
    for i = 1, math.min(#data.items, 11) do
        local it = data.items[i]
        if goodItem(it) then
            local sa = it.sa == true or nil
            local img = tostring(sa and 1000000 + it.model or it.model)
            if not acs[img] then
                acs[img] = { title = it.title, named = it.named == true, bone = it.bone,
                    model = it.model, sa = sa, c1 = tonumber(it.c1), c2 = tonumber(it.c2) }
                config.custom[img] = acs[img]
            end
            config.bones = config.bones or {}
            config.bones[img] = it.bone ~= acs[img].bone and it.bone or nil
            local c1, c2 = tonumber(it.c1) or 0, tonumber(it.c2) or 0
            if whole(c1, -2147483648, 2147483647) and whole(c2, -2147483648, 2147483647) then
                config.colors[img] = (c1 ~= 0 or c2 ~= 0) and { c1, c2 } or nil
            end
            local p = {}
            for k = 1, 9 do p[k] = it.pos[k] end
            manual[skin] = manual[skin] or {}
            manual[skin][img] = nil
            limit(p, autoPos(img, skin))
            manual[skin] = manual[skin] or {}
            manual[skin][img] = p
            dirty[skin .. '/' .. img] = { skin = skin, img = img }
            got[#got + 1] = img
        end
    end
    if #got > 0 then
        saveManual()
        return got
    end
end

X.version = tonumber(thisScript().version) or 0
do
    local REPO = 'https://raw.githubusercontent.com/meatwiss/fitroom/main/'
    local TEMP = ROOT .. '\\update'
    local bit = require('bit')
    local busy = false

    local crc32 = function(s)
        local c = -1
        for i = 1, #s do
            c = bit.bxor(c, s:byte(i))
            for _ = 1, 8 do c = bit.bxor(bit.rshift(c, 1), bit.band(0xEDB88320, -bit.band(c, 1))) end
        end
        return bit.tohex(bit.bnot(c))
    end

    local kind = 'base'
    X.msg = {}

    local quiet = false

    local function say(t, news, short)
        X.msg[kind] = short or t
        if quiet and not news then return end
        if not (X.shown and X.shown()) then chat(t)
        elseif not X.statusVisible() then X.toast(short or t) end
    end

    local function fail(t)
        X.dlError = t
        say(t)
    end

    local function bytes(path)
        local f = io.open(path, 'rb')
        if not f then return end
        local t = f:read('*a')
        f:close()
        return t
    end

    local function parse(t)
        local ok, data = pcall(decodeJson, t or '')
        if ok and type(data) == 'table' then return data end
    end

    local function fetch(name)
        local path = TEMP .. '\\' .. name:gsub('/', '_')
        os.remove(path)
        local status = require('moonloader').download_status
        local done = false
        downloadUrlToFile(REPO .. name .. '?t=' .. os.time(), path, function(_, st)
            if st == status.STATUSEX_ENDDOWNLOAD then done = true end
        end)
        local till = os.clock() + 60
        while not done and os.clock() < till do wait(50) end
        if done then return bytes(path), path end
    end

    local function target(name) return BASE .. '\\' .. name:gsub('/', '\\') end

    local function allowed(name)
        return name == 'acs.json' or name == 'skins.json' or name == 'sets.json' or name:match('^pos/%d+%.json$') ~= nil
    end

    local function move(from, to)
        os.remove(to)
        os.remove(bakPath(to))
        return os.rename(from, to)
    end

    local function updateBase()
        X.dlStage, X.dlFile = 'получаю список файлов…', 'base/version.json'
        local text, verPath = fetch('base/version.json')
        local remote = parse(text)
        if not remote or type(remote.files) ~= 'table' or type(remote.rev) ~= 'number' then
            return fail('не удалось получить базу с GitHub')
        end
        local mine = parse(bytes(BASE .. '\\version.json'))
        local myRev = mine and tonumber(mine.rev)
        if myRev and remote.rev < myRev then return say('твоя база новее, чем на GitHub') end
        local need = {}
        for name, hash in pairs(remote.files) do
            if not allowed(name) then return fail('в списке базы лишний файл, обновление отменено') end
            local have = mine and mine.files and mine.files[name]
            if not doesFileExist(target(name)) or (remote.rev ~= myRev and have ~= hash) then
                need[#need + 1] = name
            end
        end
        if #need == 0 and remote.rev == myRev then return say('база актуальна') end
        say(('качаю базу, файлов: %d'):format(#need))
        local got = {}
        X.dlStage, X.dlDone, X.dlTotal, X.progress = 'качаю файлы', 0, #need, 0
        for i, name in ipairs(need) do
            X.dlFile = name
            local data, path = fetch('base/' .. name)
            if not data or crc32(data) ~= remote.files[name] then
                return fail('не скачался файл ' .. name .. ', попробуй позже')
            end
            got[name] = path
            X.dlDone, X.progress = i, i / #need
        end
        X.dlStage, X.dlFile = 'сохраняю базу…', nil
        mkdir(BASE)
        mkdir(BASE .. '\\pos')
        for name, path in pairs(got) do
            if not move(path, target(name)) then return fail('не удалось записать ' .. name) end
        end
        if not move(verPath, BASE .. '\\version.json') then return fail('не удалось записать version.json') end
        reloadBase(true)
        X.seenBase, X.newBase = (text:gsub('\r\n', '\n')), nil
        local log = remote.changelog
        local last = type(log) == 'table' and log[#log]
        local notes = last and type(last.notes) == 'string' and last.notes or ''
        local shown = X.shown and X.shown()
        local word = myRev and 'база обновлена' or 'база скачана'
        if myRev or not shown then
            say(word .. (myRev and notes ~= '' and ': ' .. notes or not shown and ', открыть: /frm' or ''))
        end
    end

    local function checkScript()
        local v = parse((fetch('version.json')))
        if v and type(v.version) == 'number' then
            local changes = {}
            for _, c in ipairs(type(v.changes) == 'table' and v.changes or {}) do
                if type(c) == 'table' and type(c.text) == 'string' then
                    changes[#changes + 1] = { type = c.type, text = c.text }
                end
            end
            config.news = { version = v.version, date = type(v.date) == 'string' and v.date or nil, changes = changes }
            saveSettings()
        end
        if v and type(v.version) == 'number' and v.version > X.version then
            X.newScript = v
            say(('есть новый скрипт %.1f, обнови в настройках'):format(v.version), true,
                ('Доступна версия %.1f'):format(v.version))
        elseif v then
            say('у тебя последняя версия')
        else
            say('не удалось проверить версию на GitHub')
        end
    end

    local function checkBase()
        local remote = parse((fetch('base/version.json')))
        local mine = parse(bytes(BASE .. '\\version.json'))
        if not remote or type(remote.rev) ~= 'number' then return say('не удалось проверить базу на GitHub') end
        X.newBase = mine and tonumber(mine.rev) and remote.rev > mine.rev or nil
        if X.newBase then
            say('есть новая база, обнови в настройках', true, 'Доступна новая база')
        else
            say('база актуальна')
        end
    end

    local function installScript()
        X.dlStage = 'Скачиваю скрипт…'
        local data = fetch('FitRoom.lua')
        local version = data and tonumber(data:match("script_version%(['\"]([%d%.]+)['\"]%)"))
        if not version or version <= X.version or not data:find("script_name('FitRoom')", 1, true)
            or not loadstring(data) then
            return say('новый скрипт не прошёл проверку, оставляю старый')
        end
        local path = thisScript().path
        local old = bytes(path)
        bakDirs(ROOT .. '\\FitRoom.lua')
        local backup = old and io.open(bakPath(ROOT .. '\\FitRoom.lua'), 'wb')
        if not backup then return say('не удалось сделать копию скрипта') end
        backup:write(old)
        backup:close()
        local f = io.open(path, 'wb')
        if not f then return say('не удалось записать скрипт') end
        f:write(data)
        f:close()
        say('скрипт обновлён, перезапускаю')
        wait(500)
        thisScript():reload()
    end

    local function run(what, job)
        if busy then return X.notify('загрузка уже идёт') end
        busy, kind, quiet = true, what, false
        X.msg[what] = nil
        X.busy, X.dlKind, X.dlError = true, what, nil
        X.dlStage, X.dlFile, X.dlDone, X.dlTotal, X.progress = nil, nil, 0, 0, nil
        lua_thread.create(function()
            mkdir(ROOT)
            mkdir(TEMP)
            local ok, err = pcall(job)
            busy, X.busy, X.progress, X.dlStage, X.dlFile = false, false, nil, nil, nil
            if not ok then
                print(err)
                fail('ошибка обновления, смотри moonloader.log')
            end
        end)
    end

    function X.hasBase()
        return doesFileExist(BASE .. '\\version.json') and doesFileExist(BASE .. '\\acs.json')
    end

    function X.update() run('base', updateBase) end
    function X.checkScript()
        run('script', function()
            X.dlStage = 'Проверяю версию…'
            checkScript()
            X.lastCheck = os.date('%H:%M')
        end)
    end
    function X.updateScript() run('script', installScript) end

    function X.autoCheck()
        if busy then return end
        run('base', function()
            quiet = true
            checkBase()
            kind = 'script'
            checkScript()
            X.lastCheck = os.date('%H:%M')
        end)
    end
end

local openMenu

do
    X.animList = {
        { 'berserk', 'Берсерк', 1 }, { 'druid', 'Друид', 1 }, { 'werewolf1', 'Оборотень', 2 },
        { 'lich1', 'Лич', 1 }, { 'witch1', 'Ведьма', 1 }, { 'viking1', 'Медведь', 1 },
        { 'friren1', 'Фрирен', 1 }, { 'police1', 'Полиция', 1 }, { 'military1', 'Армия', 1 },
        { 'magican1', 'Магический', 1 }, { 'gangster1', 'Devil Company', 1 },
        { 'ilum1', 'Масонский', 1 }, { 'goose', 'Панк (ShadowMoon)', 1 },
        { 'warrior1', 'Crimson Hearth', 1 }, { 'arlekin1', 'Маскарад', 1 }, { 'snwblzrd1', 'Ледяной маг', 1 },
        { 'tentacle1', 'Steam Punk', 1 }, { 'snowman1', 'Снеговик', 2 },
        { 'zombieb', 'Зомби', 2 }, { 'cowboy1', 'Ковбой', 1 }, { 'skate', 'Роллер (муж)', 2 },
        { 'skatef', 'Роллер (жен)', 2 }, { 'chubrik', 'Чубрик', 2, 14093 },
        { 'stray', 'Stray', 2, 12780 }, { 'dog', 'Собака', 2, 14358 }, { 'deer', 'Олень', 2, 3150 },
        { 'gang1', 'Гангстер 1', 3 }, { 'gang2', 'Гангстер 2', 3 }, { 'swat', 'SWAT', 3 },
        { 'drunkman', 'Пьяный', 3 }, { 'blindman', 'Слепой (Вузи)', 3 }, { 'jogger', 'Бегун', 3 },
        { 'fatman', 'Толстяк', 3 }, { 'oldfatman', 'Старый толстяк', 3 }, { 'oldman', 'Старик', 3 },
        { 'shuffle', 'Шаркающий', 3 }, { 'woman', 'Женская', 3 }, { 'sexywoman', 'Женская (sexy)', 3 },
        { 'pro', 'Женская (pro)', 3 }, { 'busywoman', 'Женская (деловая)', 3 },
        { 'shopping', 'Женская (с покупками)', 3 }, { 'jogwoman', 'Женская (бег)', 3 },
        { 'fatwoman', 'Женская (полная)', 3 }, { 'oldwoman', 'Женская (пожилая)', 3 },
        { 'oldfatwoman', 'Женская (полная пожилая)', 3 },
    }

    local BY_SET = {
        ['Белый панк'] = 'goose', ['Чёрный панк'] = 'goose', ['Всадник'] = 'cowboy1', ['Лич'] = 'lich1', ['Фрирен'] = 'friren1', ['Медведь'] = 'viking1',
        ['Ведьма'] = 'witch1', ['Друид'] = 'druid', ['Чёрный мечник'] = 'berserk', ['Devil Company'] = 'gangster1',
        ['Масонский'] = 'ilum1', ['Армейский'] = 'military1', ['Полицейский'] = 'police1', ['Магический'] = 'magican1',
        ['Crimson Hearth'] = 'warrior1', ['Новогодний маскарад'] = 'arlekin1', ['Ледяной маг'] = 'snwblzrd1', ['Steam Punk'] = 'tentacle1',
    }

    function X.animBySet()
        local worn_ = {}
        for _, img in ipairs(wornList()) do worn_[img] = true end
        for _, set in ipairs(X.sets or {}) do
            local group = set.rarity == 1 and BY_SET[set.name:match('^Crimson Hearth') or set.name]
            if group then
                local cats, need, got = {}, 0, 0
                for _, img in ipairs(set.items) do
                    local cat = catOf(img) or img
                    if not cats[cat] then cats[cat], need = true, need + 1 end
                    if worn_[img] then got = got + 1 end
                end
                if need >= 3 and got >= need then return group, set.name end
            end
        end
    end

    local files
    local applied, appliedSkin, appliedAt = nil, nil, 0
    local loading, failed, warned = {}, {}, nil

    function X.animFiles()
        if files then return files end
        files = {}
        local f = io.open(getGameDirectory() .. '\\data\\animgrp.dat', 'r')
        if not f then return files end
        for line in f:lines() do
            local group, file = line:match('^%s*([%w_]+)%s*,%s*([%w_]+)%s*,%s*walkcycle')
            if group then files[group] = file end
        end
        f:close()
        return files
    end

    local orig, ours = nil, nil
    local function groupOf()
        local ffi = require('ffi')
        return ffi.cast('int*', getCharPointer(PLAYER_PED) + 0x4D4)
    end

    function X.animRestore()
        if not applied or not doesCharExist(PLAYER_PED) then return end
        local now = groupOf()
        if orig and now[0] == ours then now[0] = orig end
        applied = nil
    end

    local function animEntry(group)
        for _, a in ipairs(X.animList) do
            if a[1] == group then return a end
        end
    end

    function X.animSet(group)
        if group ~= nil then
            local entry = animEntry(group)
            if not entry then return end
            if entry[4] and (not doesCharExist(PLAYER_PED) or getCharModel(PLAYER_PED) ~= entry[4]) then
                return X.notify('«' .. entry[2] .. '» работает только на скине с ID ' .. entry[4])
            end
        end
        config.anim, warned = group, nil
        saveSettings()
    end

    local function load_(ifp)
        if loading[ifp] or (failed[ifp] and os.clock() - failed[ifp] < 10) then return end
        loading[ifp] = true
        lua_thread.create(function()
            requestAnimation(ifp)
            local till = os.clock() + 5
            while not hasAnimationLoaded(ifp) and os.clock() < till do wait(50) end
            if hasAnimationLoaded(ifp) then failed[ifp] = nil else failed[ifp] = os.clock() end
            loading[ifp] = nil
        end)
    end

    function X.animStep()
        if not doesCharExist(PLAYER_PED) or not sampIsLocalPlayerSpawned() then return end
        if isCharDead(PLAYER_PED) then applied = nil return end
        local group = config.anim or X.animBySet()
        if not config.animOn or not group or config.off then return X.animRestore() end
        if isCharInAnyCar(PLAYER_PED) then
            if config.hideInCar ~= false then X.animRestore() end
            return
        end
        local skin = getCharModel(PLAYER_PED)
        local entry = animEntry(group)
        if not entry then return X.animRestore() end
        if entry[4] and skin ~= entry[4] then
            X.animRestore()
            if not swap.id and not pending and warned ~= group .. skin then
                warned = group .. skin
                X.notify('«' .. entry[2] .. '» работает только на скине с ID ' .. entry[4])
            end
            return
        end
        local file = X.animFiles()[group]
        if not file then return X.animRestore() end
        if file:lower() ~= 'ped' and not hasAnimationLoaded(file) then return load_(file) end
        if applied ~= group or appliedSkin ~= skin or os.clock() - appliedAt > 2 then
            local before = groupOf()[0]
            if before ~= ours or not orig then orig = before end
            setAnimGroupForChar(PLAYER_PED, group)
            ours = groupOf()[0]
            applied, appliedSkin, appliedAt = group, skin, os.clock()
        end
    end
end

local function buildUI()
    local ffi = require('ffi')
    local RAW2, V4 = imgui.ImVec2, imgui.ImVec4
    local Z = 1
    local function V2(x, y) return RAW2((x or 0) * Z, (y or 0) * Z) end
    local opened = imgui.new.bool(false)
    local search, presetName = imgui.new.char[96](), imgui.new.char[64]()
    local skinSearch, skinNum = imgui.new.char[96](), imgui.new.char[8]()
    local animSearch = imgui.new.char[64]()
    local hud, hudMode = nil, 1
    local hudBefore, drag = nil, nil
    local cache, cacheKey = {}, nil
    local skinCache, skinCacheKey = nil, nil
    local rotating, part, current, tab = false, 1, nil, 1

    local PARTS = {
        { 'Все' }, { 'Голова', 2, 17, 18 }, { 'Тело', 1, 15, 16 },
        { 'Руки', 3, 4, 5, 6, 13, 14 }, { 'Ноги', 7, 8, 9, 10, 11, 12 }, { '' },
    }
    local BONES = {
        'Спина', 'Голова', 'Левое плечо', 'Правое плечо', 'Левая кисть', 'Правая кисть',
        'Левое бедро', 'Правое бедро', 'Левая стопа', 'Правая стопа', 'Правая голень',
        'Левая голень', 'Левое предплечье', 'Правое предплечье', 'Левая ключица',
        'Правая ключица', 'Шея', 'Челюсть',
    }
    local SHORT = { 'Голова', 'Лицо', 'Рука', 'Грудь', 'Плечо', 'Спина',
        'Бот. Л', 'Бот. П', 'Нож', 'Броня', 'Сумка', 'Аура' }
    local SLOT_BONE = { 2, 2, 5, 1, 3, 1, 9, 10, 8, 1, 6, 1 }

    local G = { fade = 1, dt = 0.016, a = {}, font = {}, scroll = {} }

    local function rgb(hex, a)
        return V4(math.floor(hex / 65536) % 256 / 255, math.floor(hex / 256) % 256 / 255, hex % 256 / 255, a or 1)
    end
    local THEMES = {
        light = {
            glass = rgb(0xEDEAE4, 0.98), sheet = rgb(0xDEDAD2), card = rgb(0xFFFFFF), hover = rgb(0xE9EDFF),
            line = rgb(0x1C1D22, 0.10), line2 = rgb(0x1C1D22, 0.20), text = rgb(0x1C1D22), mute = rgb(0x62656F),
            faint = rgb(0x9A9CA5), gold = rgb(0x3552E8), goldHi = rgb(0x4A68FF), ink = rgb(0xFFFFFF),
            red = rgb(0xD23B4B), green = rgb(0x17804A), black = rgb(0x000000), dangerBg = rgb(0xFBE3E6),
        },
        dark = {
            glass = rgb(0x131418, 0.97), sheet = rgb(0x21232A), card = rgb(0x2C2F38), hover = rgb(0x3A3F4E),
            line = rgb(0xFFFFFF, 0.09), line2 = rgb(0xFFFFFF, 0.18), text = rgb(0xF2F2F4), mute = rgb(0xA0A3AD),
            faint = rgb(0x6C6F7A), gold = rgb(0x6C84FF), goldHi = rgb(0x8598FF), ink = rgb(0xFFFFFF),
            red = rgb(0xFF707C), green = rgb(0x5FD396), black = rgb(0x000000), dangerBg = rgb(0x47262C),
        },
    }
    local ACCENTS = {
        { 0x6C84FF, 0x8598FF, 0xFFFFFF, 0x3552E8 }, { 0xE5AC3F, 0xF2BE58, 0x201703, 0xA86F00 },
        { 0x2FB880, 0x45CC94, 0x04190F, 0x107A50 }, { 0x9B6CFF, 0xAE87FF, 0xFFFFFF, 0x6A38D8 },
    }
    local C = {}
    local function theme()
        local light = config and config.light
        for k, v in pairs(THEMES[light and 'light' or 'dark']) do C[k] = v end
        local a = ACCENTS[config and config.accent or 1] or ACCENTS[1]
        C.gold, C.goldHi, C.ink = rgb(light and a[4] or a[1]), rgb(light and a[1] or a[2]), rgb(light and 0xFFFFFF or a[3])
    end
    for k, v in pairs(THEMES.dark) do C[k] = v end
    local AXIS = { rgb(0xF0605A), rgb(0x6FD46A), rgb(0x56A4FF) }

    local function col(c, a)
        return imgui.GetColorU32Vec4(V4(c.x, c.y, c.z, c.w * (a or 1) * G.fade))
    end
    local function mix(a, b, t)
        return V4(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t, a.w + (b.w - a.w) * t)
    end
    local function anim(key, target, speed)
        local v = G.a[key] or 0
        v = v + (target - v) * math.min(1, G.dt * (speed or 14))
        if math.abs(target - v) < 0.002 then v = target end
        G.a[key] = v
        return v
    end

    imgui.OnInitialize(function()
        local io_ = imgui.GetIO()
        io_.IniFilename = nil
        local _, height = getScreenResolution()
        Z = math.max(1, math.min(1.6, height / 900))
        G.base = Z
        local ok, dir = pcall(getFolderPath, 0x14)
        if not ok then return end
        G.textRanges = imgui.new.ImWchar[9](0x20, 0xFF, 0x400, 0x52F, 0x2010, 0x2027, 0x2190, 0x2193, 0)
        local ranges = G.textRanges
        local function load_(file, size)
            local path = dir .. '\\' .. file
            local f = io.open(path, 'rb')
            if not f then return end
            f:close()
            return io_.Fonts:AddFontFromFileTTF(path, math.floor(size * Z * 0.9 + 0.5), nil, ranges)
        end
        G.font.body = load_('arial.ttf', 16)
        G.font.small = load_('arial.ttf', 14)
        G.font.bold = load_('arialbd.ttf', 15)
        G.font.title = load_('arialbd.ttf', 19)
        G.font.set = load_('arial.ttf', 14)
        G.font.setb = load_('arialbd.ttf', 14)
        G.font.seth = load_('arialbd.ttf', 15.5)
        local fa = getWorkingDirectory() .. '\\resource\\fonts\\fa-solid-900.ttf'
        local f = io.open(fa, 'rb')
        if f then
            f:close()
            G.faRanges = imgui.new.ImWchar[3](0xf000, 0xf8ff, 0)
            G.fa = io_.Fonts:AddFontFromFileTTF(fa, math.floor(22 * Z + 0.5), nil, G.faRanges)
        end
    end)

    local function push(f) if G.font[f or 'body'] then imgui.PushFont(G.font[f or 'body']) return true end end
    local function pop(p) if p then imgui.PopFont() end end

    local function measure(text, f)
        local p = push(f)
        local s = imgui.CalcTextSize(text)
        pop(p)
        return s.x / Z, s.y / Z
    end

    local function text(dl, x, y, str, c, f, a)
        local p = push(f)
        dl:AddText(RAW2(math.floor(x * Z), math.floor(y * Z)), col(c or C.text, a), str)
        pop(p)
    end

    local function center(dl, x, y, w, h, str, c, f, a)
        local tw, th = measure(str, f)
        text(dl, x + (w - tw) / 2, y + (h - th) / 2, str, c, f, a)
    end

    local function box(dl, x, y, w, h, c, r, a)
        dl:AddRectFilled(V2(x, y), V2(x + w, y + h), col(c, a), (r or 8) * Z)
    end
    local function frame(dl, x, y, w, h, c, r, th, a)
        dl:AddRect(V2(x, y), V2(x + w, y + h), col(c, a), (r or 8) * Z, 15, (th or 1) * Z)
    end

    local function fit(str, width, f)
        if measure(str, f) <= width then return str, '' end
        local cut, space = '', nil
        for ch in str:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
            if measure(cut .. ch, f) > width then break end
            if ch == ' ' then space = #cut end
            cut = cut .. ch
        end
        if space and space > 0 then return str:sub(1, space), str:sub(space + 2) end
        return cut, str:sub(#cut + 1)
    end
    local function ellipsis(str, width, f)
        if measure(str, f) <= width then return str end
        return (fit(str, width - measure('...', f), f)) .. '...'
    end
    local function twoLines(str, width, f)
        local first, rest = fit(str, width, f)
        if rest == '' then return first end
        return first, ellipsis(rest, width, f)
    end
    local function wrap(str, width, f)
        local out = {}
        while str ~= '' and #out < 12 do
            local line, rest = fit(str, width, f)
            if line == '' then break end
            out[#out + 1], str = line, rest
        end
        return out
    end

    local FA = {
        close = 0xf00d, starFull = 0xf005, search = 0xf002, sort = 0xf0dc, copy = 0xf0c5, save = 0xf0ea,
        trash = 0xf1f8, reset = 0xf0e2, refresh = 0xf2f1, check = 0xf00c, pin = 0xf08d, back = 0xf053,
        next = 0xf054, down = 0xf078, up = 0xf077, plus = 0xf067, car = 0xf1b9, power = 0xf011, theme = 0xf042,
        gear = 0xf013, fold = 0xf068, unfold = 0xf077, hanger = 0xf553, move = 0xf0b2, rotate = 0xf2f1,
        size = 0xf31e, user = 0xf007, gem = 0xf3a5, shirt = 0xf553, book = 0xf02e,
    }
    local function utf8char(n)
        return string.char(224 + math.floor(n / 4096), 128 + math.floor(n / 64) % 64, 128 + n % 64)
    end

    local function glyph(dl, kind, cx, cy, s, c, a)
        local u, k = col(c, a), s / 16
        if G.fa and FA[kind] then
            local str, size = utf8char(FA[kind]), s * 0.95 * Z
            imgui.PushFont(G.fa)
            local m, base = imgui.CalcTextSize(str), imgui.GetFontSize()
            imgui.PopFont()
            local q = size / base
            dl:AddTextFontPtr(G.fa, size, RAW2(math.floor(cx * Z - m.x * q / 2), math.floor(cy * Z - m.y * q / 2)), u, str)
            return
        end
        if kind == 'user' or kind == 'gem' or kind == 'shirt' or kind == 'book' then kind = 'hanger' end
        local function P(x, y) return V2(cx + x * k, cy + y * k) end
        local function L(x1, y1, x2, y2) dl:AddLine(P(x1, y1), P(x2, y2), u, 1.7 * Z) end
        local function path(...)
            local t = { ... }
            for i = 1, #t - 3, 2 do L(t[i], t[i + 1], t[i + 2], t[i + 3]) end
        end
        if kind == 'close' then L(-5, -5, 5, 5) L(-5, 5, 5, -5)
        elseif kind == 'star' or kind == 'starFull' then
            local pts = {}
            for i = 0, 9 do
                local r, an = i % 2 == 0 and 8 or 3.6, -math.pi / 2 + i * math.pi / 5
                pts[i + 1] = { math.cos(an) * r, math.sin(an) * r }
            end
            for i = 1, 10 do
                local p, q = pts[i], pts[i % 10 + 1]
                if kind == 'starFull' then dl:AddTriangleFilled(P(0, 0), P(p[1], p[2]), P(q[1], q[2]), u)
                else L(p[1], p[2], q[1], q[2]) end
            end
        elseif kind == 'search' then dl:AddCircle(P(-1, -1), 5 * k * Z, u, 20, 1.7 * Z) L(3, 3, 7, 7)
        elseif kind == 'sort' then path(-4, 6, -4, -6, -7, -3) L(-4, -6, -1, -3) path(4, -6, 4, 6, 1, 3) L(4, 6, 7, 3)
        elseif kind == 'refresh' then
            path(6, -2, 4, -5, 0, -7, -4, -5, -6, -1, -5, 3, -2, 6, 2, 6, 5, 4) path(7, -7, 6, -2, 1, -3)
        elseif kind == 'copy' then path(-2, -6, 6, -6, 6, 3, 3, 3) path(-6, -3, 3, -3, 3, 7, -6, 7, -6, -3)
        elseif kind == 'save' then path(-5, -7, 5, -7, 5, 7, 0, 3, -5, 7, -5, -7)
        elseif kind == 'trash' then L(-7, -4, 7, -4) path(-5, -4, -4, 7, 4, 7, 5, -4) path(-2, -4, -2, -7, 2, -7, 2, -4)
        elseif kind == 'reset' then
            path(-6, -2, -4, -5, 0, -7, 4, -5, 6, -1, 5, 3, 2, 6, -2, 6, -5, 4) path(-7, -7, -6, -2, -1, -3)
        elseif kind == 'check' then path(-6, 0, -2, 5, 6, -5)
        elseif kind == 'pin' then path(-4, -7, 4, -7, 3, -2, 6, 2, -6, 2, -3, -2, -4, -7) L(0, 2, 0, 8)
        elseif kind == 'back' then path(3, -6, -3, 0, 3, 6)
        elseif kind == 'down' then path(-5, -2, 0, 3, 5, -2)
        elseif kind == 'up' then path(-5, 2, 0, -3, 5, 2)
        elseif kind == 'next' then path(-3, -6, 3, 0, -3, 6)
        elseif kind == 'plus' then L(-6, 0, 6, 0) L(0, -6, 0, 6)
        elseif kind == 'car' then path(-7, 3, -7, -1, -4, -5, 4, -5, 7, -1, 7, 3, -7, 3) L(-5, 3, -5, 6) L(5, 3, 5, 6)
        elseif kind == 'power' then dl:AddCircle(P(0, 1), 6 * k * Z, u, 24, 1.7 * Z) L(0, -8, 0, -1)
        elseif kind == 'theme' then dl:AddCircle(P(0, 0), 7 * k * Z, u, 24, 1.7 * Z) dl:AddCircleFilled(P(0, 0), 3.5 * k * Z, u, 16)
        elseif kind == 'gear' then
            for i, knob in ipairs({ 3, -3, 1 }) do
                local ly = (i - 2) * 6
                L(-7, ly, 7, ly)
                dl:AddCircleFilled(P(knob, ly), 2.6 * k * Z, u, 12)
            end
        elseif kind == 'fold' then L(-6, 5, 6, 5)
        elseif kind == 'unfold' then path(-6, 3, 0, -4, 6, 3)
        elseif kind == 'hanger' then path(0, -2, 0, -4, 2, -5, 2, -7, -1, -7) path(0, -2, -8, 5, 8, 5, 0, -2)
        elseif kind == 'move' then
            L(-8, 0, 8, 0) L(0, -8, 0, 8) path(-5, -3, -8, 0, -5, 3) path(5, -3, 8, 0, 5, 3)
            path(-3, -5, 0, -8, 3, -5) path(-3, 5, 0, 8, 3, 5)
        elseif kind == 'rotate' then
            path(-6, 5, -6, -2, -3, -6, 3, -6, 6, -2, 6, 5) path(3, 2, 6, 5, 9, 2)
        elseif kind == 'size' then L(-7, 7, 7, -7) path(1, -7, 7, -7, 7, -1) path(-7, 1, -7, 7, -1, 7)
        end
    end

    local function hit(id, x, y, w, h)
        imgui.SetCursorScreenPos(V2(x, y))
        local clicked = imgui.InvisibleButton(id, V2(w, h))
        return clicked, imgui.IsItemHovered(), imgui.IsItemActive()
    end

    local function button(dl, id, x, y, w, h, o)
        local clicked, hover, down = hit(id, x, y, w, h)
        local t = anim(id, hover and 1 or 0)
        local bg, fg = C.card, C.text
        if o.kind == 'gold' then bg, fg = mix(C.gold, C.goldHi, t), C.ink
        elseif o.kind == 'danger' then bg, fg = mix(C.dangerBg, C.red, t * 0.2), mix(C.red, C.text, 0.25)
        elseif o.kind == 'clear' then bg, fg = V4(C.text.x, C.text.y, C.text.z, 0.08 * t), mix(C.mute, C.text, t)
        else bg = mix(C.card, C.hover, t) end
        if o.kind == 'calm' then bg, fg = mix(C.sheet, C.gold, o.active and 1 or t), mix(C.text, C.ink, o.active and 1 or t) end
        if o.on then bg, fg = V4(C.gold.x, C.gold.y, C.gold.z, 0.13 + 0.07 * t), C.gold end
        local d = down and 1 or 0
        box(dl, x, y + d, w, h, bg, o.r or 9)
        if o.kind ~= 'gold' and o.kind ~= 'clear' then frame(dl, x, y + d, w, h, o.on and C.gold or C.line, o.r or 9, 1, o.on and 0.5 or 1) end
        local f = o.font or 'body'
        if o.label and o.icon then
            local lw, lh = measure(o.label, f)
            local sx = x + (w - lw - 22) / 2
            glyph(dl, o.icon, sx + 8, y + h / 2 + d, 14, fg)
            text(dl, sx + 22, y + (h - lh) / 2 + d, o.label, fg, f)
        elseif o.icon then
            glyph(dl, o.icon, x + w / 2, y + h / 2 + d, o.size or 15, fg)
        else
            center(dl, x, y + d, w, h, o.label, fg, f)
        end
        if hover and o.tip then G.tip = o.tip end
        return clicked
    end

    local function segmented(dl, id, x, y, w, h, names, value)
        box(dl, x, y, w, h, C.sheet, h / 2)
        local each = (w - 6) / #names
        local pos = anim(id .. 'pos', value - 1, 16)
        box(dl, x + 3 + pos * each, y + 3, each, h - 6, C.gold, (h - 6) / 2)
        local result = value
        for i, name in ipairs(names) do
            local bx = x + 3 + (i - 1) * each
            local clicked, hover = hit(id .. i, bx, y, each, h)
            if clicked then result = i end
            local near = math.max(0, 1 - math.abs(pos - (i - 1)))
            center(dl, bx, y, each, h, name, mix(hover and C.text or mix(C.mute, C.text, 0.5), C.ink, near), 'small')
        end
        return result
    end

    local function field(dl, id, x, y, w, h, buf, hint, icon, flags)
        box(dl, x, y, w, h, C.sheet, 9)
        local pad = icon and 30 or 10
        local p = push('body')
        imgui.PushStyleColor(imgui.Col.FrameBg, V4(0, 0, 0, 0))
        imgui.PushStyleColor(imgui.Col.FrameBgHovered, V4(0, 0, 0, 0))
        imgui.PushStyleColor(imgui.Col.FrameBgActive, V4(0, 0, 0, 0))
        imgui.PushStyleColor(imgui.Col.Text, C.text)
        imgui.SetCursorScreenPos(V2(x + pad - 6, y + (h - imgui.GetFrameHeight() / Z) / 2))
        imgui.PushItemWidth((w - pad) * Z)
        imgui.InputText('##' .. id, buf, ffi.sizeof(buf), flags or 0)
        imgui.PopItemWidth()
        local typing = imgui.IsItemActive()
        imgui.PopStyleColor(4)
        pop(p)
        frame(dl, x, y, w, h, typing and C.gold or C.line, 9, 1, typing and 0.8 or 1)
        if icon then glyph(dl, icon, x + 16, y + h / 2, 14, C.faint) end
        if not typing and ffi.string(buf) == '' then
            local _, th = measure(hint)
            text(dl, x + pad + 2, y + (h - th) / 2, ellipsis(hint, w - pad - 8), C.faint)
        end
    end

    local function scrollBegin(dl, id, x, y, w, h, content)
        local s = G.scroll[id] or { pos = 0, to = 0 }
        G.scroll[id] = s
        local max = math.max(0, content - h)
        local io_ = imgui.GetIO()
        if io_.MouseWheel ~= 0 and imgui.IsMouseHoveringRect(V2(x, y), V2(x + w, y + h)) and imgui.IsWindowHovered() then
            s.to = s.to - io_.MouseWheel * 70
        end
        if max > 0 then
            local th = math.max(30, h * h / content)
            local _, hover, down = hit(id .. 'bar', x + w - 8, y, 8, h)
            if down and io_.MouseDelta.y ~= 0 then
                s.to = s.to + io_.MouseDelta.y / Z * max / math.max(1, h - th)
                s.pos = s.to
            end
            local ty = y + (h - th) * math.min(1, math.max(0, s.pos / max))
            box(dl, x + w - (hover and 7 or 4), ty, hover and 5 or 3, th, (hover or down) and C.gold or C.line2, 3)
        end
        s.to = math.min(max, math.max(0, s.to))
        s.pos = math.min(max, math.max(0, s.pos + (s.to - s.pos) * math.min(1, G.dt * 18)))
        if math.abs(s.to - s.pos) < 0.5 then s.pos = s.to end
        imgui.PushClipRect(V2(x, y), V2(x + w, y + h), true)
        return math.floor(s.pos)
    end
    local function scrollEnd() imgui.PopClipRect() end

    local function panel(name, x, y, w, h, fn)
        imgui.SetNextWindowPos(V2(x, y), imgui.Cond.Always)
        imgui.SetNextWindowSize(V2(w, h), imgui.Cond.Always)
        local f = imgui.WindowFlags
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, V2(0, 0))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowMinSize, V2(1, 1))
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowBorderSize, 0)
        imgui.Begin(name, nil, f.NoTitleBar + f.NoResize + f.NoMove + f.NoScrollbar
            + f.NoScrollWithMouse + f.NoSavedSettings + f.NoBackground
            + (name == '##main' and f.NoBringToFrontOnFocus or 0))
        fn(imgui.GetWindowDrawList(), x, y, w, h)
        imgui.End()
        imgui.PopStyleVar(3)
    end

    local function shadow(x, y, w, h, r)
        local under = imgui.GetBackgroundDrawList()
        for i = 1, 10 do box(under, x - i * 2, y - i * 2, w + i * 4, h + i * 4, C.black, r + i * 2, 0.035) end
    end

    local function glass(dl, x, y, w, h)
        shadow(x, y, w, h, 16)
        box(dl, x, y, w, h, C.glass, 16)
        frame(dl, x, y, w, h, C.line, 16)
    end

    local function partOf(bone)
        for i = 2, #PARTS - 1 do
            for k = 2, #PARTS[i] do
                if PARTS[i][k] == bone then return i end
            end
        end
        return 3
    end
    local TINT = { [2] = rgb(0x4C72B8), [3] = rgb(0xB57A3D), [4] = rgb(0x3F8F6B), [5] = rgb(0x9A5287) }

    local function iconId(img, title)
        local id = iconIds[img]
        if id == nil then
            local a = acs[img]
            id = (a and a.itemId) or (title and icons.idByName(title)) or false
            iconIds[img] = id
        end
        return id or nil
    end

    local function image(dl, tex, x, y, size, part_)
        local u = part_ or 1
        dl:AddImage(tex, V2(x, y), V2(x + size, y + size), RAW2(0, 0), RAW2(u, u), col(V4(1, 1, 1, 1)))
    end
    local SKIN_PART = 0.82

    local function noIcon(dl, x, y, size)
        local c = col(C.faint, 0.9)
        local function P(px, py) return V2(x + size * px, y + size * py) end
        local function L(x1, y1, x2, y2) dl:AddLine(P(x1, y1), P(x2, y2), c, math.max(1, size / 32) * Z) end
        L(0.22, 0.28, 0.78, 0.28) L(0.78, 0.28, 0.78, 0.72) L(0.78, 0.72, 0.22, 0.72) L(0.22, 0.72, 0.22, 0.28)
        L(0.22, 0.66, 0.40, 0.48) L(0.40, 0.48, 0.54, 0.62) L(0.54, 0.62, 0.64, 0.53) L(0.64, 0.53, 0.78, 0.66)
        dl:AddCircleFilled(P(0.63, 0.40), size * 0.045 * Z, c, 12)
        L(0.18, 0.82, 0.82, 0.18)
    end

    local function drawIcon(dl, x, y, size, img, title, bone)
        local id = icons_ok and iconId(img, title)
        local has, big = false, false
        if id then has, big = icons.has(id) end
        local tex
        if has then
            if big and size >= 32 then tex = icons.big(id, true) end
            tex = tex or icons.get(id)
        end
        if tex then return image(dl, tex, x, y, size) end
        box(dl, x, y, size, size, C.sheet, size / 4)
        noIcon(dl, x, y, size)
    end

    local function boneOf(r)
        local a = info(r.img)
        return a and a.bone or r.bone or 1
    end

    local function rows()
        local query = lower(ffi.string(search))
        local key = table.concat(wornList(), ',') .. '.' .. part .. '.' .. (X.slotFilter or 0) .. '.' .. (config.order or 0) .. '.' .. (X.listRev or 0) .. query
        if key == cacheKey then return cache end
        local list_ = {}
        for img, a in pairs(acs) do list_[#list_ + 1] = { img = img, model = a.model } end
        local all, match = {}, X.finder(query)
        for _, r in ipairs(list_) do
            local a = acs[r.img]
            r.title = (a and utf(a.title)) or r.name
            r.fav = config.fav[r.img] and 1 or 0
            r.on = slotOf(r.img) and 1 or 0
            local ok = part == 1 or (part == #PARTS and r.fav == 1) or partOf(boneOf(r)) == part
            local t = lower(r.title .. ' ' .. (r.name or '') .. ' ' .. r.model)
            if ok and X.slotFilter then
                local cat
                if a then
                    cat = catOf(r.img)
                else
                    local item = icons_ok and icons.slot and icons.slot(icons.idByName(r.title))
                    if lower(r.title):find('аура', 1, true) then cat = 12
                    else cat = config.cat[r.img] or item or slotFor(r.title, nil, boneOf(r)) end
                end
                ok = cat == X.slotFilter
            end
            if ok and match(t) then all[#all + 1] = r end
        end
        X.seed = X.seed or os.time() % 100000
        for _, r in ipairs(all) do
            r.plain = r.model < 20000 and 1 or 0
            r.id = acs[r.img] and tonumber(acs[r.img].itemId) or 0
            local h, name = X.seed, tostring(r.img)
            for i = 1, #name do h = (h * 131 + name:byte(i)) % 1000003 end
            r.rand = (h * 7919) % 1000003
        end
        table.sort(all, function(a, b)
            if a.on ~= b.on then return a.on > b.on end
            if a.fav ~= b.fav then return a.fav > b.fav end
            if a.plain ~= b.plain then return a.plain < b.plain end
            if config.order == 3 and a.rand ~= b.rand then return a.rand < b.rand end
            if (a.id > 0) ~= (b.id > 0) then return a.id > 0 end
            local x, y = a.id, b.id
            if x == 0 then x, y = a.model, b.model end
            if x ~= y then
                if config.order == 2 then return x < y end
                return x > y
            end
            return a.img < b.img
        end)
        cache, cacheKey = all, key
        return all
    end


    local function toggleFav(img)
        config.fav[img] = not config.fav[img] or nil
        cacheKey = nil
        saveConfig()
    end

    local function copyCode(items, message)
        local code = makeCode(items)
        if not code then return end
        imgui.SetClipboardText(code)
        G.toast, G.toastAt = message, os.clock() + 2.5
        return true
    end

    local function savePreset(name)
        if #wornList() == 0 then G.toast, G.toastAt = 'Сначала надень что-нибудь', os.clock() + 2.5 return end
        if name == '' then name = 'Набор ' .. (#config.presets + 1) end
        config.presets[#config.presets + 1] = { name = name, items = wornList() }
        saveConfig()
        G.toast, G.toastAt = 'Пресет сохранён: ' .. name, os.clock() + 2.5
    end

    local function visualSkin()
        if config.skin and config.skin ~= config.realSkin then return config.skin end
    end
    local function ownSkin()
        return config.realSkin or (not config.skin and getCharModel(PLAYER_PED)) or nil
    end

    local function skinRows()
        local query = lower(ffi.string(skinSearch))
        local gta, old = not not config.skinGta, not not config.skinOld
        local now = visualSkin()
        local key = table.concat({ query, gta and '1' or '0', old and '1' or '0',
            tostring(now or ''), tostring(X.listRev or 0) }, '\0')
        if key == skinCacheKey then return skinCache end

        local all, seen = {}, {}
        local match = X.finder(query)
        local function add(id, name)
            local std = X.gta[id]
            if std and (name == 'Без названия' or name:find('^Скин %d+$') or name:find('^Скин$')) then
                local own = icons_ok and icons.names and icons.names[id + 191]
                name = own and own ~= 'None' and own or std.name
            end
            if not seen[id] and id ~= 0 and (not gta or id < 312)
                    and match(lower(name .. ' ' .. id .. (std and ' ' .. std.model or ''))) then
                seen[id] = true
                all[#all + 1] = { id = id, name = name, item = X.skinItems[tostring(id)] }
            end
        end
        for id, name in pairs(baseSkins) do add(tonumber(id), name) end
        for id, name in pairs(config.skinNames) do add(tonumber(id), name) end
        if gta then
            if not G.gtaIds then
                G.gtaIds = {}
                for id = 1, 311 do
                    if id ~= 74 and skinExists(id) then G.gtaIds[#G.gtaIds + 1] = id end
                end
            end
            for _, id in ipairs(G.gtaIds) do add(id, 'Без названия') end
        end
        if now then add(config.skin, 'Без названия') end
        table.sort(all, function(a, b)
            if (a.id == now) ~= (b.id == now) then return a.id == now end
            if gta then return a.id < b.id end
            if (a.item == nil) ~= (b.item == nil) then return a.item ~= nil end
            local x, y = a.item or a.id, b.item or b.id
            if x == y then x, y = a.id, b.id end
            if old then return x < y end
            return x > y
        end)
        skinCache, skinCacheKey = all, key
        return all
    end

    local function wearSkin(id)
        setSkin(id)
        saveConfig()
    end

    local function toggleSkin(id)
        if config.skin == id or (id == ownSkin() and config.skin) then
            restoreSkin()
            saveConfig()
        elseif id == ownSkin() then
            X.toast('Это твой скин, он и так на тебе')
        else
            wearSkin(id)
        end
    end

    local function skinTexture(item)
        return icons_ok and item and icons.skin(item, true)
    end

    local COLORS = { false, 0xFFFFFF, 0x202020, 0xE53935, 0xFF8F00, 0xFDD835,
        0x43A047, 0x00ACC1, 0x1E88E5, 0x5E35B1, 0xD81B60, 0xD4AF37 }

    local function signed(v) return v >= 0x80000000 and v - 0x100000000 or v end

    local function swatches(dl, img, n, x, y, w)
        local pair = config.colors[img] or { 0, 0 }
        text(dl, x, y, 'Цвет ' .. n, C.mute, 'small')
        local step = w / 6
        for i, hex in ipairs(COLORS) do
            local cx = x + ((i - 1) % 6) * step + step / 2
            local cy = y + 32 + math.floor((i - 1) / 6) * 30
            local value = hex and signed(0xFF000000 + hex) or 0
            local clicked, hover = hit('c' .. n .. '_' .. i, cx - 13, cy - 13, 26, 26)
            local r = 10 + anim('c' .. n .. '_' .. i, hover and 1 or 0) * 2
            dl:AddCircleFilled(V2(cx, cy), r * Z, col(hex and rgb(hex) or C.sheet), 24)
            dl:AddCircle(V2(cx, cy), r * Z, col(C.line2), 24, Z)
            if not hex then
                dl:AddLine(V2(cx - 6, cy + 6), V2(cx + 6, cy - 6), col(C.red), 2 * Z)
                if hover then G.tip = 'Без цвета' end
            end
            if pair[n] == value then
                dl:AddCircle(V2(cx, cy), (r + 1) * Z, col(C.glass), 24, 2 * Z)
                dl:AddCircle(V2(cx, cy), (r + 3) * Z, col(C.text), 24, 2 * Z)
            end
            if clicked then
                pair[n] = value
                config.colors[img] = (pair[1] ~= 0 or pair[2] ~= 0) and pair or nil
                saveConfig()
                if slotOf(img) then show(slotOf(img), img) end
            end
        end
        return 82
    end

    local function picker(dl, id, x, y, w, label, names, value, pick)
        local open = G.open == id
        local clicked, hover = hit(id, x, y, w, 36)
        box(dl, x, y, w, 36, hover and C.hover or C.card, 9)
        frame(dl, x, y, w, 36, open and C.gold or C.line, 9)
        local lw, lh = measure(label, 'small')
        text(dl, x + 12, y + (36 - lh) / 2, label, C.mute, 'small')
        local name = ellipsis(names[value] or tostring(value), w - lw - 56)
        local nw, nh = measure(name)
        text(dl, x + w - 30 - nw, y + (36 - nh) / 2, name, C.text)
        glyph(dl, open and 'up' or 'down', x + w - 16, y + 18, 13, C.mute)
        if clicked then G.open = not open and id or nil end
        local used = 36
        if open then
            local cw = (w - 6) / 2
            for i, item in ipairs(names) do
                local cx, cy = x + ((i - 1) % 2) * (cw + 6), y + 42 + math.floor((i - 1) / 2) * 32
                if button(dl, id .. i, cx, cy, cw, 28, { label = ellipsis(item, cw - 8, 'small'), font = 'small', on = value == i }) then
                    G.open = nil
                    pick(i)
                end
            end
            used = 42 + math.ceil(#names / 2) * 32
        end
        return used
    end

    local function reset(img)
        local skin = currentSkin()
        if manual[skin] then manual[skin][img] = nil end
        dirty[skin .. '/' .. img] = nil
        removeFile(MANUAL .. '\\' .. skin .. '\\' .. img .. '.json')
        config.bones[img], config.colors[img] = nil, nil
        saveConfig()
        if slotOf(img) then show(slotOf(img), img) end
    end

    local function pinButton(dl, x, y)
        if button(dl, 'pin', x, y, 28, 28, { icon = 'pin', on = G.pin, kind = 'clear',
                tip = G.pin and 'Открепить' or 'Закрепить: останется при свёрнутой панели' }) then
            G.pin = not G.pin or nil
        end
    end

    local function skinColors(dl, x, y, w)
        local top, parts = y, X.parts()
        text(dl, x, y, 'Цвета скина', C.text, 'bold')
        pinButton(dl, x + w - 28, y - 4)
        y = y + 28
        if #parts == 0 then
            for _, line in ipairs(wrap('У этого скина нет вариантов цвета.', w, 'small')) do
                text(dl, x, y, line, C.faint, 'small')
                y = y + 18
            end
            return y - top
        end
        local all, seen = {}, {}
        for _, p in ipairs(parts) do
            for _, n in ipairs(p.colors) do
                if not seen[n] then seen[n] = true all[#all + 1] = n end
            end
        end
        table.sort(all)
        local pick = G.paintPart or 0
        if pick > #parts then pick = 0 end
        text(dl, x, y, 'Что красить', C.mute, 'small')
        y = y + 22
        local cw = (w - 6) / 2
        for i = 0, #parts do
            local label = i == 0 and 'Всё сразу' or (parts[i].label .. ' · ' .. parts[i].now)
            if button(dl, 'pp' .. i, x + (i % 2) * (cw + 6), y + math.floor(i / 2) * 34, cw, 28,
                    { label = ellipsis(label, cw - 8, 'small'), font = 'small', on = pick == i }) then
                G.paintPart = i
            end
        end
        y = y + math.ceil((#parts + 1) / 2) * 34 + 8
        local p = parts[pick]
        local colors = p and p.colors or all
        text(dl, x, y, 'Цвет', C.mute, 'small')
        y = y + 22
        local bw = (w - 4 * 6) / 5
        for i, n in ipairs(colors) do
            local chosen = p ~= nil and p.now == n
            if not p then
                chosen = true
                for _, one in ipairs(parts) do
                    for _, have in ipairs(one.colors) do
                        if have == n and one.now ~= n then chosen = false end
                    end
                end
            end
            if button(dl, 'pn' .. n, x + ((i - 1) % 5) * (bw + 6), y + math.floor((i - 1) / 5) * 38, bw, 32,
                    { label = tostring(n), kind = chosen and 'gold' or nil }) then
                if p then
                    X.choose(p.base, n)
                else
                    for _, one in ipairs(parts) do
                        for _, have in ipairs(one.colors) do
                            if have == n then X.choose(one.base, n) end
                        end
                    end
                end
            end
        end
        y = y + math.ceil(#colors / 5) * 38 + 4
        if button(dl, 'paintreset', x, y, w, 30, { label = 'По умолчанию', font = 'small' }) then X.reset() end
        return y + 30 - top
    end

    local function scrollX(dl, id, x, y, w, h, content)
        local s = G.scroll[id] or { pos = 0, to = 0 }
        G.scroll[id] = s
        local max = math.max(0, content - w)
        local io_ = imgui.GetIO()
        if io_.MouseWheel ~= 0 and imgui.IsMouseHoveringRect(V2(x, y), V2(x + w, y + h + 12)) and imgui.IsWindowHovered() then
            s.to = s.to - io_.MouseWheel * 240
        end
        if max > 0 then
            local tw = math.max(40, w * w / content)
            local _, hover, down = hit(id .. 'bar', x, y + h + 1, w, 11)
            if down and io_.MouseDelta.x ~= 0 then
                s.to = s.to + io_.MouseDelta.x / Z * max / math.max(1, w - tw)
                s.pos = s.to
            end
            box(dl, x, y + h + 5, w, 3, C.line, 2)
            box(dl, x + (w - tw) * math.min(1, math.max(0, s.pos / max)), y + h + 4, tw, 5, (hover or down) and C.gold or C.line2, 3)
        end
        s.to = math.min(max, math.max(0, s.to))
        s.pos = math.min(max, math.max(0, s.pos + (s.to - s.pos) * math.min(1, G.dt * 16)))
        if math.abs(s.to - s.pos) < 0.5 then s.pos = s.to end
        imgui.PushClipRect(V2(x, y), V2(x + w, y + h), true)
        return math.floor(s.pos), s, max
    end

    local function fade(dl, x, y, w, h, side)
        for i = 0, 7 do
            local a = (i + 1) / 8
            if side == 'down' then box(dl, x, y + i * h / 8, w, h / 8, C.glass, 0, a)
            elseif side == 'right' then box(dl, x + i * w / 8, y, w / 8, h, C.glass, 0, a)
            else box(dl, x + (7 - i) * w / 8, y, w / 8, h, C.glass, 0, a) end
        end
    end

    local function gallery(dl, key, count, draw, x, y, w, h, vertical, cw, ch)
        local gap = 8
        if vertical then
            local columns = math.max(1, math.floor((w - 10 + gap) / (cw + gap)))
            local tw = math.floor((w - 10 - (columns - 1) * gap) / columns)
            local lines = math.ceil(count / columns)
            local off = scrollBegin(dl, key .. 'v', x, y, w, h, lines * (ch + gap) - gap)
            for row = math.floor(off / (ch + gap)), math.min(lines - 1, math.floor((off + h) / (ch + gap))) do
                for k = 0, columns - 1 do
                    local i = row * columns + k + 1
                    if i >= 1 and i <= count then draw(i, x + k * (tw + gap), y + row * (ch + gap) - off, tw, ch) end
                end
            end
            scrollEnd()
            if off + h < lines * (ch + gap) - gap - 2 then fade(dl, x, y + h - 34, w - 10, 34, 'down') end
            return
        end
        local lines = math.max(1, math.floor((h + gap) / (ch + gap)))
        local columns = math.ceil(count / lines)
        local content = columns * (cw + gap) - gap
        local prev = G.scroll[key .. 'h']
        local max = math.max(0, content - w)
        local ay, ah = y + h / 2 - 20, 40
        local left = prev and prev.pos > 1
        local right = max > 0 and (not prev or prev.pos < max - 1)
        local lc = left and hit(key .. 'prev', x + 2, ay, 28, ah)
        local rc = right and hit(key .. 'next', x + w - 30, ay, 28, ah)
        local off, s = scrollX(dl, key .. 'h', x, y, w, h, content)
        if lc then s.to = math.max(0, s.to - w + 120) end
        if rc then s.to = math.min(max, s.to + w - 120) end
        for c = math.floor(off / (cw + gap)), math.min(columns - 1, math.floor((off + w) / (cw + gap))) do
            for k = 0, lines - 1 do
                local i = c * lines + k + 1
                if i >= 1 and i <= count then draw(i, x + c * (cw + gap) - off, y + k * (ch + gap), cw, ch) end
            end
        end
        scrollEnd()
        if left then fade(dl, x, y, 46, h - 8, 'left') end
        if right then fade(dl, x + w - 46, y, 46, h - 8, 'right') end
        for _, side in ipairs({ { left, x + 2, 'back' }, { right, x + w - 30, 'next' } }) do
            if side[1] then
                box(dl, side[2], ay, 28, ah, C.glass, 10)
                frame(dl, side[2], ay, 28, ah, C.line2, 10)
                glyph(dl, side[3], side[2] + 14, ay + ah / 2, 15, C.text)
            end
        end
    end

    local function toast(msg) G.toast, G.toastAt = msg, os.clock() + 2.5 end
    X.toast = toast
    X.shown = function() return opened[0] end
    X.statusVisible = function() return G.settings and G.setTab == 4 and not G.news end

    local function card(dl, id, x, y, w, h, o)
        local row = h < 80
        local star, starHover = false, false
        if o.fav ~= nil then star, starHover = hit(id .. 'f', x + w - 24, y + (row and h - 24 or 4), 22, 22) end
        local off, offHover = false, false
        local ox = row and x + w - 24 or x + 4
        if o.off then off, offHover = hit(id .. 'x', ox, y + 4, 22, 22) end
        local clicked, hover = hit(id, x, y, w, h)
        hover = hover or starHover or offHover
        local t = anim(id, hover and 1 or 0)
        box(dl, x, y, w, h, mix(C.card, C.hover, t), 12)
        if o.on then box(dl, x, y, w, h, C.gold, 12, 0.14) end
        if o.on or o.chosen then frame(dl, x + 1, y + 1, w - 2, h - 2, C.gold, 11, 2)
        elseif t > 0.01 then frame(dl, x + 1, y + 1, w - 2, h - 2, C.line2, 11, 1, t) end
        if row then
            o.picture(x + 6, y + (h - 40) / 2, 40)
            local a, b = twoLines(o.title, w - 76, 'small')
            text(dl, x + 52, y + (b and h / 2 - 16 or h / 2 - 8), a, C.text, 'small')
            if b then text(dl, x + 52, y + h / 2, b, C.text, 'small') end
        else
            local size = math.max(36, math.min(h - 44, w - 14))
            o.picture(x + (w - size) / 2, y + 6 - t * 3, size)
            if o.on then
                box(dl, x + 4, y + h - 38, w - 8, 34, C.ink.x > 0.5 and mix(C.gold, C.black, 0.28) or C.gold, 9)
                center(dl, x, y + h - 37, w, 16, (hover and o.chosen) and 'Снять' or o.badge or 'Надето', C.ink, 'bold')
                center(dl, x, y + h - 20, w, 15, ellipsis(o.title, w - 14, 'small'), C.ink, 'small')
            else
                local a, b = twoLines(o.title, w - 12, 'small')
                center(dl, x, y + h - 37, w, b and 16 or 32, a, C.text, 'small')
                if b then center(dl, x, y + h - 21, w, 16, b, C.text, 'small') end
            end
        end
        if o.fav ~= nil and (o.fav or hover) then
            glyph(dl, o.fav and 'starFull' or 'star', x + w - 13, y + (row and h - 13 or 15), 12, o.fav and C.gold or C.faint)
        end
        if o.off then
            dl:AddCircleFilled(V2(ox + 11, y + 15), (offHover and 11 or 9) * Z, col(C.red), 20)
            glyph(dl, 'close', ox + 11, y + 15, 10, C.ink)
        end
        return clicked, hover, star, starHover, off, offHover
    end

    local function itemCard(dl, r, x, y, w, h)
        local on, chosen = slotOf(r.img) ~= nil, current == r.img
        local clicked, hover, star, starHover, off, offHover = card(dl, 'item' .. r.img, x, y, w, h, {
            title = r.title:gsub('^obj%d+_', 'Без названия ') , on = on, chosen = chosen, fav = r.fav == 1, off = on,
            picture = function(px, py, size) drawIcon(dl, px - math.floor(size * 0.05), py, size, r.img, r.title, boneOf(r)) end })
        if offHover then G.tip = 'Снять'
        elseif starHover then G.tip = r.fav == 1 and 'Убрать из избранного' or 'В избранное'
        elseif hover then G.tip = r.title .. '\n' .. (not on and 'Нажми, чтобы надеть' or chosen and 'Нажми, чтобы снять' or 'Нажми, чтобы настроить') end
        if off then
            toggle(r.img)
            if chosen then current = nil end
        elseif star then
            toggleFav(r.img)
        elseif clicked then
            if not on then
                toggle(r.img)
                current = r.img
            elseif chosen then
                toggle(r.img)
                current = nil
            else
                current = r.img
            end
            G.settings = false
        end
    end

    local function slotTiles(dl, x, y, w, columns, th)
        local n, gap = #SLOTS + 2, 4
        local cw = math.floor((w - (columns - 1) * gap) / columns)
        for i = 1, n do
            local cat = i > 2 and i - 2 or nil
            local worn_ = cat and inCat(cat)
            local on
            if i == 1 then on = part == #PARTS
            elseif i == 2 then on = not X.slotFilter and part == 1
            else on = X.slotFilter == cat end
            local bx = x + (i - 1) % columns * (cw + gap)
            local by = y + math.floor((i - 1) / columns) * (th + gap)
            local drop, dropHover = false, false
            if worn_ then drop, dropHover = hit('drop' .. cat, bx + cw - 16, by - 4, 18, 18) end
            local clicked, hover = hit('slot' .. i, bx, by, cw, th)
            local t = anim('slot' .. i, hover and 1 or 0)
            box(dl, bx, by, cw, th, on and C.gold or mix(C.sheet, C.hover, t), th / 2)
            if worn_ and not on then
                box(dl, bx, by, cw, th, C.gold, th / 2, 0.16)
                frame(dl, bx, by, cw, th, C.gold, th / 2, 1, 0.8)
            end
            if i == 1 then
                glyph(dl, 'starFull', bx + cw / 2, by + th / 2, 15, on and C.ink or C.mute)
            else
                local label = i == 2 and 'Все' or SHORT[cat]
                center(dl, bx, by, cw, th, ellipsis(label, cw - 4, 'small'),
                    on and C.ink or (worn_ and C.text or C.mute), 'small')
            end
            if worn_ then
                dl:AddCircleFilled(V2(bx + cw - 7, by + 5), (dropHover and 9 or 8) * Z, col(C.red), 16)
                glyph(dl, 'close', bx + cw - 7, by + 5, 9, C.ink)
            end
            if dropHover then G.tip = 'Снять'
            elseif hover then
                if worn_ then G.tip = SLOTS[cat] .. ': ' .. utf(info(worn_.img).title)
                elseif cat then G.tip = SLOTS[cat] .. ': свободно'
                elseif i == 1 then G.tip = 'Избранные' end
            end
            if drop then
                if current == worn_.img then current = nil end
                takeOff(worn_.img)
                saveConfig()
            elseif clicked then
                cacheKey = nil
                part, X.slotFilter = i == 1 and #PARTS or 1, cat
                current = worn_ and worn_.img or nil
                G.settings = false
            end
        end
        return math.ceil(n / columns) * (th + gap) - gap
    end

    local function skinTools(dl, x, y, w, vertical)
        local now = getCharModel(PLAYER_PED)
        local bx, sortW, extra = x, 190, 0
        if vertical then
            text(dl, x + 2, y, (visualSkin() and 'Визуальный скин ' or 'Твой скин ') .. now, C.text, 'bold')
            y, extra = y + 24, 24
        else
            text(dl, x, y + 6, (visualSkin() and 'Визуальный скин ' or 'Твой скин ') .. now, C.text, 'bold')
            bx = x + 160
        end
        local fw = vertical and w - 96 or 150
        field(dl, 'skinnum', bx, y, fw, 34, skinNum, 'Номер скина', nil, imgui.InputTextFlags.CharsDecimal)
        local id = tonumber(ffi.string(skinNum))
        if button(dl, 'skinbyid', bx + fw + 6, y, 90, 34, { label = id and visualSkin() == id and 'Снять' or 'Надеть', kind = 'gold' })
                and id then
            local key = tostring(id)
            if visualSkin() == id or (id ~= 0 and (baseSkins[key] or config.skinNames[key]
                    or (id < 312 and id ~= 74 and skinExists(id)))) then
                toggleSkin(id)
            else
                X.toast('Скина с номером ' .. key .. ' нет в базе')
            end
        end
        local sx, ry = bx + fw + 104, y
        if vertical then sx, ry, sortW = x, y + 40, w end
        local mode = config.skinGta and 3 or config.skinOld and 2 or 1
        local pick = segmented(dl, 'skinorder', sx, ry, sortW, 34, { 'Новые', 'Старые', 'GTA' }, mode)
        if pick ~= mode then
            config.skinGta, config.skinOld = pick == 3 or nil, pick == 2 or nil
            saveSettings()
        end
        local height = vertical and 74 + extra or 34
        local skin = visualSkin()
        if skin and X.series[skin] then
            config.series = config.series or {}
            local n = (config.series[tostring(skin)] or 0) + 1
            local px, py, pw = sx + sortW + 10, y, 250
            if vertical then px, py, pw = x, y + 80, w end
            local pick = segmented(dl, 'series', px, py, pw, 34, { '00', '01', '02', '03', '04', '05' }, n)
            if pick ~= n then
                config.series[tostring(skin)] = pick - 1
                saveSettings()
            end
            if vertical then height = height + 40 end
        end
        return height
    end

    local function togglePower()
        config.off = not config.off or nil
        saveSettings()
        refresh()
    end

    local function lookTools(dl, x, y, w, vertical)
        local half = math.floor((w - 6) / 2)
        local bw = math.floor((w - 190 - 3 * 6) / 4)
        local function at(i)
            if not vertical then return x + 190 + i * (bw + 6), y, bw end
            if w < 220 then return x, y + 40 * (i + 1), w end
            if i == 0 then return x, y + 40, w end
            if i == 3 then return x, y + 120, w end
            return x + (i - 1) * (half + 6), y + 80, half
        end
        field(dl, 'preset', x, y, vertical and w or 184, 34, presetName, 'Название набора')
        local function act(i, id, o)
            local bx, by, cw = at(i)
            o.font = 'small'
            return button(dl, id, bx, by, cw, 34, o)
        end
        if act(0, 'presetsave', { label = 'Сохранить набор', kind = 'gold' }) then
            savePreset(ffi.string(presetName))
            presetName[0] = 0
        end
        if act(1, 'codecopy', { label = 'Скопировать код' }) then
            if not copyCode(wornList(), 'Код скопирован, отправь его другу') then toast('Сначала надень что-нибудь') end
        end
        if act(2, 'codepaste', { label = 'Вставить код', tip = 'Скопируй чужой код и нажми сюда' }) then
            local t = imgui.GetClipboardText()
            local got = readCode(t ~= nil and ffi.string(t) or '')
            if got then
                wearSet(got)
                current = got[1]
                toast('Надето из кода: ' .. #got)
            else
                toast('В буфере нет рабочего кода')
            end
        end
        if act(3, 'aclear', { label = 'Снять всё', kind = 'danger' }) then
            takeOff()
            saveConfig()
            current = nil
        end
        return vertical and (w < 220 and 194 or 154) or 34
    end

    local function empty(dl, x, y, w, h, msg, label, id)
        local lines = wrap(msg, w - 20)
        local top = y + math.max(0, (h - #lines * 20 - 40) / 2)
        for i, line in ipairs(lines) do center(dl, x, top + (i - 1) * 20, w, 20, line, C.mute) end
        return label and button(dl, id, x + w / 2 - 90, top + #lines * 20 + 8, 180, 32, { label = label, kind = 'gold' })
    end

    local function bodyItems(dl, x, y, w, h, vertical, ch)
        if X.slotFilter == 12 then return G.auraBody(dl, x, y, w, h, vertical) end
        local all = rows()
        if #all == 0 then
            if empty(dl, x, y, w, h, 'Здесь ничего нет', 'Показать все аксессуары', 'showall') then
                X.slotFilter, part, cacheKey = nil, 1, nil
                search[0] = 0
            end
            return
        end
        local key = 'items.' .. (X.slotFilter or 0) .. '.' .. part
        gallery(dl, key, #all, function(i, cx, cy, cw, c) itemCard(dl, all[i], cx, cy, cw, c) end,
            x, y, w, h, vertical, ch < 80 and 172 or 116, ch)
    end

    local function bodySkins(dl, x, y, w, h, vertical, ch)
        local all = skinRows()
        if #all == 0 then return empty(dl, x, y, w, h, 'Названий скинов нет. Впиши номер скина в поле.') end
        gallery(dl, 'skins', #all, function(i, cx, cy, cw, c)
            local r = all[i]
            local clicked, hover = card(dl, 'skin' .. r.id, cx, cy, cw, c, {
                title = r.name, on = visualSkin() == r.id, chosen = visualSkin() == r.id, badge = 'Надет',
                picture = function(px, py, size)
                    local own = not r.item and X.gta[r.id] and icons_ok and icons.has(r.id + 191) and r.id + 191
                    local pic = r.item or own or nil
                    local tex = skinTexture(pic)
                    if tex then image(dl, tex, px, py, size, not own and SKIN_PART or nil)
                    elseif not (icons_ok and pic and icons.has(pic)) then
                        noIcon(dl, px, py, size)
                    end
                end })
            if hover then
                G.tip = r.name .. '\nID скина: ' .. r.id .. (visualSkin() == r.id and '\nНажми, чтобы снять' or ownSkin() == r.id and '\nЭто твой скин' or '')
            end
            if clicked then toggleSkin(r.id) end
        end, x, y, w, h, vertical, ch < 80 and 172 or 116, ch)
    end

    local function setWorn(items)
        for _, img in ipairs(items) do
            if not slotOf(img) then return false end
        end
        return #items > 0
    end
    local function setOn(set)
        if setWorn(set.items) then return true end
        local list = wornList()
        if G.activeSet ~= set or #list == 0 then return false end
        local own = {}
        for _, img in ipairs(set.items) do own[img] = true end
        for _, img in ipairs(list) do
            if not own[img] then return false end
        end
        return true
    end
    local function toggleSet(set)
        if setOn(set) then
            for _, img in ipairs(set.items) do
                if slotOf(img) then takeOff(img) end
            end
            G.activeSet, current = nil, nil
            saveConfig()
        else
            wearSet(set.items)
            G.activeSet = set
        end
    end

    local VARIANT = {
        ['Белый панк'] = { 'Панк', 0xF2F2F2 }, ['Чёрный панк'] = { 'Панк', 0x2A2A2A },
    }
    for color, hex in pairs({ Red = 0xE53935, Cyan = 0x00BCD4, Yellow = 0xFDD835, Green = 0x43A047,
            Purple = 0x7E57C2, Blue = 0x1E88E5 }) do
        VARIANT['Crimson Hearth ' .. color] = { 'Crimson Hearth', hex }
    end

    local function bodyLooks(dl, x, y, w, h, vertical, ch)
        G.rarity = segmented(dl, 'rarity', x, y, math.min(w, 420), 30,
            { 'Легенд.', 'Обычные', 'Хлам', 'Мои' }, G.rarity or 1)
        y, h = y + 38, h - 38
        local list = {}
        if G.rarity == 4 then
            for _, v in ipairs(config.presets) do list[#list + 1] = v end
        end
        local groups = {}
        for _, v in ipairs(X.sets or {}) do
            if (v.rarity or 4) == G.rarity then
                local var = v.shared and VARIANT[v.name]
                if not var then
                    list[#list + 1] = v
                else
                    local g = groups[var[1]]
                    if not g then
                        g = { name = var[1], variants = {} }
                        groups[var[1]] = g
                        list[#list + 1] = g
                    end
                    g.variants[#g.variants + 1] = v
                    g.order = math.max(g.order or 0, v.order or 0)
                end
            end
        end
        if G.rarity ~= 4 then
            table.sort(list, function(a, b)
                if (a.order or 0) ~= (b.order or 0) then return (a.order or 0) > (b.order or 0) end
                return a.name < b.name
            end)
        end
        G.variant = G.variant or {}
        if #list == 0 then
            return empty(dl, x, y, w, h, G.rarity == 4 and 'Надень вещи и нажми «Сохранить набор»: он появится здесь.'
                or 'В базе нет таких сэтов.')
        end
        local row, drop = ch < 80, nil
        gallery(dl, 'looks' .. G.rarity, #list, function(i, cx, cy, cw, c)
            local set, group = list[i], nil
            if list[i].variants then
                group = list[i]
                local n = G.variant[group.name]
                if not n then
                    n = 1
                    for k, v in ipairs(group.variants) do
                        if setOn(v) then n = k break end
                    end
                end
                set = group.variants[math.min(n, #group.variants)]
            end
            local title, dots = group and group.name or set.name, 0
            if group then dots = row and 1 or #group.variants end
            box(dl, cx, cy, cw, c, C.card, 12)
            frame(dl, cx, cy, cw, c, C.line, 12)
            local bx, by = cx + 10, cy + c - 38
            if row then
                text(dl, cx + 10, cy + c / 2 - 9, ellipsis(title, cw - 132 - dots * 20, 'bold'), C.text, 'bold')
                bx, by = cx + cw - 114, cy + (c - 30) / 2
            else
                text(dl, cx + 12, cy + 8, ellipsis(title, cw - 24 - dots * 20, 'bold'), C.text, 'bold')
                for k, img in ipairs(set.items) do
                    local a = acs[img]
                    if a and k <= math.floor((cw - 18) / 43) then
                        local ix = cx + 12 + (k - 1) * 43
                        drawIcon(dl, ix, cy + 38, 40, img, utf(a.title), a.bone)
                        if imgui.IsMouseHoveringRect(V2(ix, cy + 38), V2(ix + 40, cy + 78)) then G.tip = utf(a.title) end
                    end
                end
            end
            if group then
                local now = 1
                for k, v in ipairs(group.variants) do if v == set then now = k end end
                for d = 1, dots do
                    local k = row and now or d
                    local v = group.variants[k]
                    local px = row and cx + cw - 126 or cx + cw - 12 - (dots - d) * 20 - 8
                    local py = row and cy + c / 2 or cy + 17
                    local clicked = hit('var' .. i .. '_' .. d, px - 9, py - 9, 18, 18)
                    dl:AddCircleFilled(V2(px, py), 6 * Z, col(rgb(VARIANT[v.name][2])), 16)
                    dl:AddCircle(V2(px, py), (k == now and 9 or 7) * Z, col(k == now and C.gold or C.line2), 16, Z)
                    if clicked then
                        local pick = row and (now % #group.variants) + 1 or d
                        local wasOn = setOn(set)
                        G.variant[group.name] = pick
                        if wasOn and group.variants[pick] ~= set then
                            wearSet(group.variants[pick].items)
                            G.activeSet = group.variants[pick]
                        end
                    end
                end
            end
            local wear_ = row and 36 or cw - 96
            local on = setOn(set)
            if button(dl, 'pw' .. i, bx, by, wear_, 30, { label = not row and (on and 'Снять' or 'Надеть') or nil,
                    icon = row and (on and 'close' or 'check') or nil, kind = 'calm', active = on,
                    tip = row and (on and 'Снять' or 'Надеть') or nil }) then toggleSet(set) end
            if button(dl, 'pc' .. i, bx + wear_ + 6, by, 32, 30, { icon = 'copy', tip = 'Скопировать код' }) then
                copyCode(set.items, 'Код набора скопирован')
            end
            local sure = G.sure == set and os.clock() < G.sureAt
            if not set.shared and button(dl, 'pd' .. i, bx + wear_ + 44, by, 32, 30, { icon = sure and 'check' or 'trash', kind = 'danger',
                    tip = sure and 'Нажми ещё раз: удалить' or 'Удалить' }) then
                if sure then drop = i else G.sure, G.sureAt = set, os.clock() + 3 end
            end
        end, x, y, w, h, vertical, 236, row and ch or 124)
        if drop then
            table.remove(config.presets, drop)
            saveConfig()
        end
    end

    local function animTools(dl, x, y, w)
        G.animCat = segmented(dl, 'animcat', x, y + 1, w, 32, { 'Сеты', 'Прочие', 'GTA' }, G.animCat or 1)
        return 34
    end

    local function bodyAnims(dl, x, y, w, h)
        local files, query, list = X.animFiles(), lower(ffi.string(animSearch)), {}
        for _, a in ipairs(X.animList) do
            if a[3] == (G.animCat or 1) and files[a[1]] and lower(a[2]):find(query, 1, true) then
                list[#list + 1] = a
            end
        end
        if #list == 0 then
            return empty(dl, x, y, w, h, next(files) and 'Ничего не нашлось'
                or 'Не получилось прочитать data\\animgrp.dat в папке игры.')
        end
        local columns = math.max(1, math.floor((w - 10 + 6) / 170))
        local bw = math.floor((w - 10 - (columns - 1) * 6) / columns)
        local off = scrollBegin(dl, 'anims' .. (G.animCat or 1), x, y, w, h, math.ceil(#list / columns) * 40 - 6)
        for i, a in ipairs(list) do
            local bx, by = x + (i - 1) % columns * (bw + 6), y - off + math.floor((i - 1) / columns) * 40
            if by + 34 > y and by < y + h then
                local fits = not a[4] or getCharModel(PLAYER_PED) == a[4]
                local on = config.anim == a[1] and fits
                local fade = G.fade
                if not fits then G.fade = fade * 0.55 end
                local clicked = button(dl, 'anim' .. a[1], bx, by, bw, 34, { label = ellipsis(a[2], bw - 14, 'small'),
                    font = 'small', kind = on and 'gold' or nil, tip = a[4] and 'Только на скине с ID ' .. a[4] or nil })
                G.fade = fade
                if clicked then
                    if on then
                        X.animSet(nil)
                    else
                        X.animSet(a[1])
                        if config.anim == a[1] and not config.animOn then toast('Включи «Замена анимаций», чтобы увидеть') end
                    end
                end
            end
        end
        scrollEnd()
    end

    local TABS = { 'Аксессуары', 'Скины', 'Наборы' }

    function G.auraTools(dl, x, y)
        if not config.floor or config.floor == 14047 then return end
        text(dl, x, y + 8, 'Высота', C.mute, 'small')
        if button(dl, 'fzdown', x + 60, y, 36, 32, { label = '-' }) then X.floorHeight(-0.01) end
        text(dl, x + 110, y + 8, ('%+d'):format(math.floor((config.floorZ or 0) * 100 + 0.5)), C.text, 'small')
        if button(dl, 'fzup', x + 142, y, 36, 32, { label = '+' }) then X.floorHeight(0.01) end
    end

    local AURA_COLORS = {
        { 'красн', 0xF0505A }, { 'оранж', 0xF59A3A }, { 'желт', 0xF2D24A }, { 'жёлт', 0xF2D24A }, { 'золот', 0xE5AC3F },
        { 'зелен', 0x4CD07A }, { 'зелён', 0x4CD07A }, { 'голуб', 0x6FD0F5 }, { 'син', 0x4A7DFF }, { 'фиолет', 0x9B6CFF },
        { 'розов', 0xFF7AC0 }, { 'бел', 0xF4F4F6 }, { 'черн', 0x50535C }, { 'чёрн', 0x50535C },
    }
    function G.auraBody(dl, x, y, w, h, vertical)
        local worn_, query = {}, lower(ffi.string(search))
        for img, a in pairs(acs) do
            if catOf(img) == 12 then
                local low_ = lower(utf(a.title))
                if not low_:find('obj%d+_') and X.finder(query)(low_) then
                    worn_[#worn_ + 1] = { img = img, name = utf(a.title):gsub('^Аура:%s*', '') }
                end
            end
        end
        table.sort(worn_, function(a, b) return a.name < b.name end)
        G.auraGroup = segmented(dl, 'auragroup', x, y, math.min(w, 300), 32, { 'Под ногами', 'На персонаже' }, G.auraGroup or 1)
        local floor_ = G.auraGroup == 1
        local list = floor_ and X.floors or worn_
        if floor_ and not vertical then G.auraTools(dl, x + 320, y - 0) end
        y, h = y + 40, h - 40
        local columns = math.max(2, math.floor((w - 10 + 6) / (floor_ and 140 or 136)))
        if floor_ then columns = math.min(columns, #list) end
        local bw = math.floor((w - 10 - (columns - 1) * 6) / columns)
        local lines = math.ceil(#list / columns) * 36
        local tools = floor_ and vertical and 40 or 0
        local off = scrollBegin(dl, 'auralist' .. G.auraGroup, x, y, w, h, lines + tools - 2)
        for i, item in ipairs(list) do
            local bx, by = x + (i - 1) % columns * (bw + 6), y - off + math.floor((i - 1) / columns) * 36
            if by + 32 > y and by < y + h then
                local on, id, name
                if floor_ then on, id, name = config.floor == item[1], 'fa' .. item[1], item[2]
                else on, id, name = slotOf(item.img) ~= nil, 'sa' .. item.img, item.name end
                local hit_ = button(dl, id, bx, by, bw, 32, { label = ellipsis(name, bw - 26, 'small'), font = 'small',
                    kind = on and 'gold' or nil })
                if on then frame(dl, bx, by, bw, 32, C.text, 9, 1.5, 0.7) end
                local low = lower(name)
                for _, c in ipairs(AURA_COLORS) do
                    if low:find(c[1], 1, true) then
                        dl:AddCircleFilled(V2(bx + 10, by + 16), 4 * Z, col(rgb(c[2])), 12)
                        break
                    end
                end
                if hit_ then
                    if floor_ then
                        X.floorSet(not on and item[1] or nil)
                    else
                        toggle(item.img)
                        current = slotOf(item.img) and item.img or nil
                    end
                end
            end
        end
        local ty = y - off + lines
        if floor_ and vertical and ty + 32 > y and ty < y + h then G.auraTools(dl, x, ty + 4) end
        scrollEnd()
    end

    local function layoutNow()
        local l = config.layout
        return (l == 'left' or l == 'right') and l or 'bottom'
    end

    local function zoomNow()
        local l = layoutNow()
        return config.zoom and config.zoom[l] or 0.9
    end

    local function panelRect(sw, sh)
        local layout = layoutNow()
        if layout == 'left' or layout == 'right' then
            local w = config.sideW or math.min(304, math.floor(sw * 0.36))
            w = math.max(math.max(280, math.min(304, math.floor(sw * 0.36))), math.min(w, math.floor(sw * 0.75)))
            local y = layout == 'left' and math.min(math.floor(sh * 0.34), sh - 600)
                or math.min(math.floor(sh * 0.22), sh - 640)
            y = math.max(10, y)
            return layout == 'left' and 10 or sw - w - 10, y, w, sh - y - 10
        end
        local base = 52 + 42 - 8 + 18 + (tab == 3 and 38 or 0)
        local lines = config.lines or (G.tall and 2 or 1)
        lines = math.max(1, math.min(math.max(lines, G.tall and 2 or 1), math.floor((sh - 20 - base) / 140)))
        local w = math.min(sw - 20, math.max(1080, config.wide or 0))
        local h = math.min(sh - 20, base + lines * 140)
        return math.floor((sw - w) / 2), sh - h - 10, w, h
    end

    local function mainPanel(dl, x, y, w, h)
        glass(dl, x, y, w, h)
        local layout = layoutNow()
        local vertical = layout == 'left' or layout == 'right'
        local ix, iw = x + 12, w - 24

        local hx, hy, hw, hh = x + 16, y, w - 32, 10
        if vertical then hx, hy, hw, hh = layout == 'left' and x + w - 10 or x, y + 16, 10, h - 32 end
        local _, over, held = hit('resize', hx, hy, hw, hh)
        if held then
            local m = imgui.GetIO().MousePos
            local screen = getScreenResolution() / Z
            if vertical then
                local want = layout == 'left' and m.x / Z - x or x + w - m.x / Z
                local least = math.max(280, math.min(304, math.floor(screen * 0.36)))
                config.sideW = math.floor(math.max(least, math.min(want, screen * 0.75)))
            else
                local base = 52 + 42 - 8 + 18 + (tab == 3 and 38 or 0)
                config.lines = math.max(G.tall and 2 or 1, math.floor((y + h - m.y / Z - base) / 140 + 0.5))
                local _, height = getScreenResolution()
                config.lines = math.min(config.lines, math.max(1, math.floor((height / Z - 20 - base) / 140)))
            end
            G.resize = true
        elseif G.resize then
            G.resize = nil
            saveSettings()
        end
        if not vertical then
            for side = 0, 1 do
                local ex = x + side * (w - 8)
                local _, eover, eheld = hit('resize' .. side, ex, y + 16, 8, h - 32)
                if eheld then
                    local screen = getScreenResolution() / Z
                    local want = math.abs(imgui.GetIO().MousePos.x / Z - (x + w / 2)) * 2
                    config.wide = math.floor(math.max(1080, math.min(want, screen - 20)))
                end
                box(dl, ex + 2, y + h / 2 - 24, 4, 48, (eover or eheld) and C.gold or C.line2, 2)
                if eover or eheld then G.tip = 'Потяни, чтобы изменить ширину' end
                if not eheld and G.wideSave == side then G.wideSave = nil saveSettings() end
                if eheld then G.wideSave = side end
            end
        end
        local grip = (over or held) and C.gold or C.line2
        if vertical then box(dl, layout == 'left' and x + w - 7 or x + 3, y + h / 2 - 24, 4, 48, grip, 2)
        else box(dl, x + w / 2 - 24, y + 3, 48, 4, grip, 2) end
        if over or held then G.tip = 'Потяни, чтобы изменить размер' end

        local rx = x + w - 44
        local function tool(id, icon, tip, on)
            local clicked = button(dl, id, rx, y + 10, 32, 32, { icon = icon, tip = tip, on = on, kind = 'clear' })
            rx = rx - 36
            return clicked
        end
        if tool('close', 'close', 'Закрыть') then opened[0] = false end
        if tool('fold', 'fold', 'Свернуть панель') then G.collapsed, G.settings = true, false end
        G.gearRect = { rx, y + 10, 32, 32 }
        if tool('gear', 'gear', 'Настройки', G.settings) then G.settings = not G.settings end
        if X.newBase or X.newScript then
            local g = G.gearRect
            dl:AddCircleFilled(V2(g[1] + 26, g[2] + 6), 5 * Z, col(C.red), 12)
        end
        if tool('power', 'power', config.off and 'Визуалки выключены' or 'Визуалки включены', not config.off) then
            togglePower()
        end
        if tab == 1 then
            G.sortRect = { rx, y + 10, 32, 32 }
            if tool('order', 'sort', 'Порядок вещей', G.menu) then G.menu = not G.menu end
        end

        if tab == 1 then
            if #wornList() > 0 then
                if tool('offall', 'trash', 'Снять всё') then
                    G.undo = wornList()
                    takeOff()
                    saveConfig()
                    current = nil
                end
            elseif G.undo and tool('undo', 'reset', 'Вернуть снятое') then
                wearSet(G.undo)
                G.undo = nil
            end
        end

        local tabsW = vertical and iw or (w < 860 and 270 or 310)
        if vertical then
            if rx + 32 > ix + 92 then text(dl, ix + 2, y + 13, 'FitRoom', C.text, 'title') end
            y = y + 42
        end
        local new = segmented(dl, 'tab', ix, y + 10, tabsW, 34, TABS, tab)
        if new ~= tab then tab, current = new, nil end

        local cy
        if vertical then
            cy = y + 52
            if tab == 1 then
                field(dl, 'search', ix, cy, iw, 34, search, 'Поиск', 'search')
                cy = cy + 40
                cy = cy + slotTiles(dl, ix, cy, iw, math.max(5, math.min(#SLOTS + 2, math.floor((iw + 4) / 62))), 30) + 10
            elseif tab == 2 then
                field(dl, 'skinsearch', ix, cy, iw, 34, skinSearch, 'Поиск скина', 'search')
                cy = cy + 40 + skinTools(dl, ix, cy + 40, iw, true) + 10
            elseif tab == 3 then
                cy = cy + lookTools(dl, ix, cy, iw, true) + 10
            end
        else
            local sx, right = ix + tabsW + 10, rx + 28
            if tab == 1 then
                field(dl, 'search', sx, y + 10, right - sx, 34, search, 'Поиск', 'search')
            elseif tab == 2 then
                field(dl, 'skinsearch', sx, y + 10, right - sx, 34, skinSearch, 'Поиск скина', 'search')
            end
            local th = 34
            cy = y + 52
            if tab == 1 then slotTiles(dl, ix, cy, iw, #SLOTS + 2, th)
            elseif tab == 2 then skinTools(dl, ix, cy + (th - 34) / 2, iw)
            elseif tab == 3 then lookTools(dl, ix, cy + (th - 34) / 2, iw)
            end
            cy = cy + th + 8
        end

        local ph = G.panel.y + G.panel.h - cy - (vertical and 12 or 18)
        local ch = 132
        local body = tab == 1 and bodyItems or tab == 2 and bodySkins or tab == 3 and bodyLooks or G.auraBody
        if ph >= 40 then body(dl, ix, cy, iw, ph, vertical, ch) end
    end

    local function orderMenu(sw, sh)
        local b = G.sortRect
        local w, h = 220, 118
        local x = math.max(10, math.min(sw - w - 10, b[1] + b[3] - w))
        local y = math.min(sh - h - 10, b[2] + b[4] + 6)
        G.menuRect = { x, y, w, h }
        panel('##order', x, y, w, h, function(dl)
            glass(dl, x, y, w, h)
            for i, name in ipairs({ 'Сначала новые', 'Сначала старые', 'Случайные' }) do
                if button(dl, 'order' .. i, x + 6, y + 6 + (i - 1) * 36, w - 12, 34,
                        { label = name, font = 'small', kind = 'clear', on = ((config.order or 0) == 1 and 0 or config.order or 0) == ({ 0, 2, 3 })[i] }) then
                    config.order, G.menu = ({ 0, 2, 3 })[i], false
                    X.seed, X.listRev = os.time() % 100000 + math.floor(os.clock() * 1000), (X.listRev or 0) + 1
                    saveSettings()
                end
            end
        end)
    end

    local function mouse()
        local m = imgui.GetIO().MousePos
        return m.x / Z, m.y / Z
    end

    local function under(r_)
        if not r_ then return false end
        local mx, my = mouse()
        return mx >= r_[1] and my >= r_[2] and mx < r_[1] + r_[3] and my < r_[2] + r_[4]
    end

    local function clickAway()
        if not imgui.IsMouseClicked(0) then return end
        if G.menu and not under(G.menuRect) and not under(G.sortRect) then G.menu = false end
    end

    local function folded(sw, sh)
        local layout = layoutNow()
        local w, h = 112, 40
        local x, y = math.floor((sw - w) / 2), sh - h - 10
        if layout == 'left' then x, y = 10, math.floor(sh / 2) elseif layout == 'right' then x, y = sw - w - 10, math.floor(sh / 2) end
        G.anchor = { x = x, y = y, w = w }
        panel('##folded', x, y, w, h, function(dl)
            glass(dl, x, y, w, h)
            if button(dl, 'unfold', x + 4, y + 4, w - 8, h - 8, { label = 'FitRoom', icon = 'unfold', kind = 'gold' }) then
                G.collapsed = false
            end
        end)
    end

    local function itemView(dl, img, x, y, w)
        local top = y
        local a, slot = info(img), slotOf(img)
        local title, skin = utf(a.title), currentSkin()
        local lines = wrap(title, w - 66, 'title')
        for i, line in ipairs(lines) do text(dl, x, y + (i - 1) * 25, line, C.text, 'title') end
        if button(dl, 'back', x + w - 28, y - 2, 28, 28, { icon = 'close', kind = 'clear', tip = 'Скрыть настройки' }) then current, G.pin = nil, nil end
        pinButton(dl, x + w - 60, y - 2)
        y = y + #lines * 25 + 2
        local status, color = 'Позиция примерная, поправь', C.red
        if manual[skin] and manual[skin][img] then status, color = 'Твоя настройка', C.gold
        elseif serverPos(img, skin) then status, color = 'Точно под этот скин', C.green
        elseif predict(img, skin) then status, color = 'Подобрано по другому скину', C.mute end
        text(dl, x, y, slot and status or 'Не надета', slot and color or C.mute, 'small')
        y = y + 24
        if not slot then
            if button(dl, 'wear', x, y, w, 40, { label = 'Надеть', kind = 'gold', font = 'bold' }) then toggle(img) end
            return y + 40 - top
        end
        if button(dl, 'hud', x, y, w, 40, { label = 'Подвинуть', icon = 'move', kind = 'gold', font = 'bold', tip = 'Двигать, крутить и менять размер прямо на персонаже' }) then
            hud, hudMode, drag = img, 1, nil
            local m = manual[skin] and manual[skin][img]
            hudBefore = { img = img, skin = skin, pos = m and { unpack(m) } or nil }
            opened[0] = false
        end
        y = y + 46
        local bw = math.floor((w - 18 - 84) / 3)
        if button(dl, 'off', x, y, 84, 34, { label = 'Снять', kind = 'danger', font = 'small' }) then
            toggle(img)
            current = nil
        end
        local bx = x + 90
        if button(dl, 'fav', bx, y, bw, 34, { icon = config.fav[img] and 'starFull' or 'star', on = config.fav[img],
                tip = config.fav[img] and 'Убрать из избранного' or 'В избранное' }) then
            toggleFav(img)
        end
        if button(dl, 'code', bx + bw + 6, y, bw, 34, { icon = 'copy', tip = 'Скопировать код вещи' }) then
            copyCode({ img }, 'Код вещи скопирован')
        end
        local sure = G.resetImg == img and os.clock() < G.resetAt
        if button(dl, 'reset', bx + 2 * (bw + 6), y, bw, 34, { icon = sure and 'check' or 'reset', kind = sure and 'danger' or nil,
                tip = sure and 'Нажми ещё раз: твоя настройка сотрётся' or 'Вернуть положение и цвет как было' }) then
            if sure then
                G.resetImg = nil
                reset(img)
            else
                G.resetImg, G.resetAt = img, os.clock() + 3
            end
        end
        y = y + 44
        y = y + swatches(dl, img, 1, x, y, w)
        if button(dl, 'more', x, y, w, 30, { label = G.more and 'Скрыть лишнее' or 'Ещё настройки', icon = G.more and 'up' or 'down', font = 'small', kind = 'clear' }) then
            G.more = not G.more
        end
        y = y + 36
        if not G.more or not slotOf(img) then return y - top end
        y = y + swatches(dl, img, 2, x, y, w)
        y = y + picker(dl, 'pcat', x, y, w, 'Слот', SLOTS, worn[slotOf(img)].cat, function(i)
            config.cat[img] = i
            takeOff(img)
            wear(img)
            saveConfig()
        end) + 6
        y = y + picker(dl, 'pbone', x, y, w, 'Кость', BONES, a.bone, function(i)
            config.bones[img] = i ~= acs[img].bone and i or nil
            saveConfig()
            if slotOf(img) then show(slotOf(img), img) end
        end) + 10
        return y - top
    end

    local LAYOUTS = { 'bottom', 'left', 'right' }

    local function setRow(dl, x, y, w, h, label, hint, hintColor)
        box(dl, x, y, w, h, C.card, 12, 0.7)
        local ty = y + (math.min(h, 56) - (hint and 36 or 18)) / 2
        text(dl, x + 14, ty, label, C.text, 'bold')
        if hint then text(dl, x + 14, ty + 19, ellipsis(hint, w - 80, 'small'), hintColor or C.mute, 'small') end
    end

    local function setSwitch(dl, id, x, y, w, label, hint, on, hintColor)
        setRow(dl, x, y, w, 56, label, hint, hintColor)
        local t = anim(id, on and 1 or 0)
        box(dl, x + w - 54, y + 17, 40, 22, mix(C.sheet, C.gold, t), 11)
        dl:AddCircleFilled(V2(x + w - 43 + 18 * t, y + 28), 8 * Z, col(mix(C.mute, C.ink, t)), 20)
        return (hit(id, x, y, w, 56))
    end

    local function setLook(dl, x, y, w)
        local z = math.floor(zoomNow() * 10 + 0.5)
        setRow(dl, x, y, w, 50, 'Масштаб')
        local step = 0
        if button(dl, 'zoomless', x + w - 118, y + 10, 30, 30, { label = '-', r = 15 }) then step = -1 end
        center(dl, x + w - 86, y + 10, 44, 30, z * 10 .. '%', C.text, 'small')
        if button(dl, 'zoommore', x + w - 40, y + 10, 30, 30, { label = '+', r = 15 }) then step = 1 end
        if step ~= 0 then
            config.zoom = config.zoom or {}
            config.zoom[layoutNow()] = math.max(8, math.min(16, z + step)) / 10
            saveSettings()
        end

        setRow(dl, x, y + 58, w, 50, 'Тема')
        local light = segmented(dl, 'theme', x + w - 190, y + 67, 180, 32, { 'Тёмная', 'Светлая' }, config.light and 2 or 1) == 2
        if light ~= (config.light == true) then
            config.light = light or nil
            saveSettings()
        end

        setRow(dl, x, y + 116, w, 50, 'Цвет')
        for i, a in ipairs(ACCENTS) do
            local cx, cy = x + w - (#ACCENTS - i) * 34 - 26, y + 141
            local clicked = hit('accent' .. i, cx - 14, cy - 14, 28, 28)
            if (config.accent or 1) == i then dl:AddCircle(V2(cx, cy), 13 * Z, col(C.text), 24, 2 * Z) end
            dl:AddCircleFilled(V2(cx, cy), 9 * Z, col(rgb(config.light and a[4] or a[1])), 24)
            if clicked then
                config.accent = i
                saveSettings()
            end
        end
        return 166
    end

    local function setWork(dl, x, y, w)
        setRow(dl, x, y, w, 90, 'Где стоит панель')
        local now = 1
        for i, l in ipairs(LAYOUTS) do
            if layoutNow() == l then now = i end
        end
        local new = segmented(dl, 'layout', x + 10, y + 46, w - 20, 34, { 'Снизу', 'Слева', 'Справа' }, now)
        if new ~= now then
            config.layout = LAYOUTS[new]
            saveSettings()
        end

        if setSwitch(dl, 'incar', x, y + 98, w, 'Прятать в транспорте', 'Чтобы вещи не торчали из машины', config.hideInCar ~= false) then
            config.hideInCar = config.hideInCar == false
            saveSettings()
            refresh()
        end

        setRow(dl, x, y + 162, w, 56, 'Размер панели', 'Тяни за её край мышью')
        if button(dl, 'sizereset', x + w - 100, y + 174, 90, 32, { label = 'Сбросить', font = 'small', r = 16 }) then
            config.lines, config.sideW, config.wide = nil, nil, nil
            saveSettings()
        end
        return 218
    end

    local function statusColor(t)
        if t:find('^Доступна') then return C.gold, 'bold' end
        if t:find('^не ') or t:find('ошибка') then return C.red, 'small' end
        if t:find('актуальна') or t:find('последняя') or t:find('обновлена') then return C.green, 'small' end
        return C.mute, 'small'
    end

    local function statusLine(dl, x, y, w, t)
        local c, f = statusColor(t)
        text(dl, x, y, ellipsis(t, w, f), c, f)
    end

    local function progressBar(dl, x, y, w)
        local k = math.max(0, math.min(1, X.progress or 0))
        box(dl, x, y, w, 8, C.sheet, 4)
        if k > 0 then box(dl, x, y, math.max(8, w * k), 8, C.gold, 4) end
        text(dl, x, y + 14, ('%d%%'):format(math.floor(k * 100)), C.text, 'bold')
        if (X.dlTotal or 0) > 0 then
            local n = ('%d / %d'):format(X.dlDone or 0, X.dlTotal)
            text(dl, x + w - measure(n, 'small'), y + 14, n, C.mute, 'small')
        end
    end

    local function cardDot(dl, x, y, title)
        dl:AddCircleFilled(V2(x + 24 + measure(title, 'bold'), y + 19), 4 * Z, col(C.red), 12)
    end

    local CHANGE = { new = 'Добавлено', upd = 'Изменено', fix = 'Исправлено', del = 'Убрано' }

    local function changeColor(kind)
        if kind == 'new' then return C.green elseif kind == 'del' then return C.red
        elseif kind == 'fix' then return rgb(config.light and 0xA86F00 or 0xE5AC3F) end
        return C.gold
    end

    local function newsView(dl, x, y, w, h)
        local news = config.news
        if button(dl, 'newsback', x, y, 32, 32, { icon = 'back', tip = 'Назад' }) then G.news = false end
        text(dl, x + 42, y + (news.date and 0 or 8), ('Что нового в %.1f'):format(news.version), C.text, 'bold')
        if news.date then text(dl, x + 42, y + 18, news.date, C.mute, 'small') end

        local items, total = {}, 0
        for _, c in ipairs(news.changes) do
            local lines = wrap(c.text, w - 108, 'small')
            local tall = math.max(20, #lines * 18) + 10
            items[#items + 1] = { kind = CHANGE[c.type] and c.type or 'upd', lines = lines, tall = tall }
            total = total + tall
        end
        local top, room = y + 42, h - 42
        local cy = top - scrollBegin(dl, 'news', x, top, w, room, total)
        for _, item in ipairs(items) do
            local color = changeColor(item.kind)
            box(dl, x, cy, 86, 20, color, 10, 0.16)
            center(dl, x, cy, 86, 20, CHANGE[item.kind], color, 'small')
            for i, line in ipairs(item.lines) do
                text(dl, x + 96, cy + 2 + (i - 1) * 18, line, C.text, 'small')
            end
            cy = cy + item.tall
        end
        scrollEnd()
    end

    local function baseCard(dl, x, y, w)
        if G.verRaw ~= X.seenBase then
            G.verRaw = X.seenBase
            local ok, v = pcall(decodeJson, X.seenBase or '')
            G.ver = ok and type(v) == 'table' and v or nil
        end
        local v, count = G.ver, X.count or { 0, 0 }
        local last = v and type(v.changelog) == 'table' and v.changelog[#v.changelog]

        local title = not v and 'База не скачана' or last and last.date and 'База от ' .. last.date or 'База скачана'
        setRow(dl, x, y, w, 128, title, ('Аксессуаров: %d, скинов: %d'):format(count[1], count[2]))
        if X.newBase then cardDot(dl, x, y, title) end
        if X.busy and X.dlKind == 'base' and X.dlStage then
            statusLine(dl, x + 14, y + 56, w - 28, 'Загрузка базы…')
            progressBar(dl, x + 14, y + 84, w - 28)
        else
            statusLine(dl, x + 14, y + 56, w - 28,
                X.msg.base or (last and type(last.notes) == 'string' and last.notes) or '')
            if button(dl, 'update', x + 10, y + 86, w - 20, 32, { label = v and 'Обновить базу' or 'Скачать базу',
                    kind = (not v or X.newBase) and 'gold' or nil, font = 'small', r = 16 }) then
                X.update()
            end
        end
    end

    local function scriptCard(dl, x, y, w)
        local new = X.newScript
        local name = ('Скрипт %.1f'):format(X.version)
        local checked = X.lastCheck and 'Проверено в ' .. X.lastCheck or 'Ещё не проверялся'
        local hint = checked
        if new then
            hint = ('%.1f → %.1f'):format(X.version, new.version)
            if type(new.date) == 'string' then hint = hint .. ' · ' .. new.date end
        end
        setRow(dl, x, y, w, 134, name, hint)
        if new then cardDot(dl, x, y, name) end

        local stage = X.busy and X.dlKind == 'script' and X.dlStage or nil
        local installing = stage == 'Скачиваю скрипт…'
        statusLine(dl, x + 14, y + 52, w - 28, stage or X.msg.script or '')
        if new then text(dl, x + 14, y + 70, checked, C.mute, 'small') end

        local half = math.floor((w - 28) / 2)
        if button(dl, 'checkscript', x + 10, y + 92, new and half or w - 20, 32, { font = 'small', r = 16,
                label = stage and not installing and 'Загрузка…' or 'Проверить' }) and not X.busy then
            X.checkScript()
        end
        if new and button(dl, 'updscript', x + 18 + half, y + 92, half, 32, { font = 'small', r = 16,
                label = installing and 'Загрузка…' or 'Обновить', kind = 'gold' }) and not X.busy then
            X.updateScript()
        end
    end

    local LINKS = {
        { 'BlastHack', 'https://www.blast.hk/threads/260497/' },
        { 'Telegram', 'https://t.me/talker123bot' },
    }

    local function setUpdates(dl, x, y, w, sh)
        local h = sh - 104
        local news = config.news
        local has = news and type(news.version) == 'number' and type(news.changes) == 'table' and #news.changes > 0
        if G.news and has then return newsView(dl, x, y, w, h) end

        local top = y - scrollBegin(dl, 'updates', x, y, w, h, 374)
        local cw = w - 10
        baseCard(dl, x, top, cw)
        scriptCard(dl, x, top + 136, cw)

        local fade = G.fade
        if not has then G.fade = fade * 0.5 end
        if button(dl, 'news', x, top + 278, cw, 32, { label = 'Что нового', font = 'small', r = 16 }) and has then
            G.news = true
        end
        G.fade = fade

        if setSwitch(dl, 'auto', x, top + 318, cw, 'Проверять обновления', 'База и скрипт: при запуске и раз в 3 часа', config.autoCheck == true) then
            config.autoCheck = not config.autoCheck
            saveSettings()
        end

        scrollEnd()
    end

    local function setAnims(dl, x, y, w, sh)
        local label = 'Замена анимаций'
        if setSwitch(dl, 'animon', x, y, w, label, 'Могут быть запрещены правилами проекта', config.animOn, C.red) then
            config.animOn = not config.animOn or nil
            saveSettings()
        end
        for _, a in ipairs(X.animList) do
            if a[1] == config.anim then
                local lx = x + 20 + measure(label, 'bold')
                local fits = not a[4] or getCharModel(PLAYER_PED) == a[4]
                text(dl, lx, y + 11, ellipsis('· ' .. a[2], x + w - 60 - lx, 'small'), fits and C.gold or C.mute, 'small')
            end
        end
        animTools(dl, x, y + 64, w)
        field(dl, 'animsearch', x, y + 106, w - 40, 34, animSearch, 'Поиск анимации', 'search')
        if button(dl, 'animreset', x + w - 34, y + 106, 34, 34, { icon = 'reset',
                kind = config.anim and 'danger' or 'clear', tip = 'Сбросить выбранную анимацию' }) and config.anim then
            X.animSet(nil)
        end
        local h = sh - 256
        bodyAnims(dl, x, y + 148, w, h)
        return 148 + h
    end

    local function movable(id, x, y, w, h, sw, sh, off, grab, save)
        local m = imgui.GetIO().MousePos
        local mx, my = m.x / Z, m.y / Z
        local px = math.max(0, math.min(sw - w, x + off[1]))
        local py = math.max(0, math.min(sh - h, y + off[2]))
        if imgui.IsMouseClicked(0) and mx >= px and mx < px + w - grab and my >= py and my < py + 44 then
            G.move = { id = id, mx - px, my - py }
        end
        local held = G.move
        if held and held.id == id then
            px = math.max(0, math.min(sw - w, mx - held[1]))
            py = math.max(0, math.min(sh - h, my - held[2]))
            off = { math.floor(px - x), math.floor(py - y) }
            if not imgui.IsMouseDown(0) then
                G.move = nil
                save(off)
                saveSettings()
            end
        end
        return px, py, off
    end

    local function settingsWindow(sw, sh)
        local views = { setLook, setWork, setAnims, setUpdates }
        G.setTab = G.setTab or 1
        local w = 372
        local x, y
        local room = layoutNow() == 'bottom' and G.panel and G.panel.y - 8
        local h = math.floor(math.min(sh - 10, math.max(440, math.min(500, room or 500))))
        local top = math.max(0, math.floor(room and room - h or (sh - h) / 2 - 40))
        x, y, G.setOff = movable('set', math.floor((sw - w) / 2), top, w, h, sw, sh,
            G.setOff or config.setPos or { 0, 0 }, 232, function(o) config.setPos = o end)
        G.anchor = { x = x, y = y, w = w, h = h }
        panel('##set', x, y, w, h, function(dl)
            glass(dl, x, y, w, h)
            text(dl, x + 18, y + 14, 'Настройки', C.text, 'title')
            for i, link in ipairs(LINKS) do
                if button(dl, 'link' .. i, x + w - 226 + (i - 1) * 90, y + 11, 84, 30,
                        { label = G.copied == i and os.clock() < G.copiedAt and 'Готово' or link[1],
                            font = 'small', r = 15, tip = 'Скопировать ссылку' }) then
                    imgui.SetClipboardText(link[2])
                    G.copied, G.copiedAt = i, os.clock() + 1.5
                end
            end
            if button(dl, 'setclose', x + w - 42, y + 11, 30, 30, { icon = 'close', kind = 'clear', tip = 'Закрыть' }) then
                G.settings = false
            end
            G.setTab = segmented(dl, 'settab', x + 12, y + 52, w - 24, 36, { 'Вид', 'Панель', 'Анимки', 'Обновления' }, G.setTab)
            if X.newBase or X.newScript then
                dl:AddCircleFilled(V2(x + w - 19, y + 60), 4 * Z, col(C.red), 12)
            end
            if G.setTab ~= 4 then G.news = false end
            views[G.setTab](dl, x + 12, y + 96, w - 24, h)
        end)
    end

    local function inspector(sw, sh)
        if G.settings then return settingsWindow(sw, sh) end
        local img = tab ~= 2 and current and acs[current] and current or nil
        local key = img or (tab == 2 and #X.parts() > 0 and 'paint') or nil
        if not key then return end
        if key ~= G.shown then G.shown, G.open, G.scroll.side, G.sideH = key, nil, nil, nil end
        local layout, p = layoutNow(), G.panel
        local w = 252
        local x, y, room
        if layout == 'bottom' then
            x, room = p.x + p.w - w, math.max(p.y - 20, math.min(sh - 20, 420))
        else
            x, y = layout == 'left' and p.x + p.w + 10 or p.x - w - 10, p.y
            room = sh - 10 - y
        end
        local h = math.min(room, (G.sideH or 300) + 24)
        if h < 80 then return end
        if not y then y = math.max(0, p.y - 10 - h) end
        config.sidePos = config.sidePos or {}
        x, y, G.sideOff = movable('side', x, y, w, h, sw, sh, G.sideOff or config.sidePos[layout] or { 0, 0 }, 76,
            function(o) config.sidePos[layout] = o end)
        panel('##side', x, y, w, h, function(dl)
            glass(dl, x, y, w, h)
            local off = scrollBegin(dl, 'side', x, y + 6, w - 4, h - 12, G.sideH or 0)
            if key == 'paint' then G.sideH = skinColors(dl, x + 14, y + 12 - off, w - 30) + 6
            else G.sideH = itemView(dl, img, x + 14, y + 12 - off, w - 30) + 6 end
            scrollEnd()
        end)
    end

    local PED_BONE = { 3, 5, 32, 22, 34, 24, 41, 51, 43, 53, 52, 42, 33, 23, 31, 21, 4, 8 }
    ffi.cdef[[ typedef struct { float rx, ry, rz; unsigned int f; float ux, uy, uz, p1;
        float ax, ay, az, p2; float x, y, z, p3; } AksMatrix; ]]
    local getHierarchy = ffi.cast('void* (__cdecl*)(void*)', 0x734A40)
    local getBoneIndex = ffi.cast('int (__cdecl*)(void*, int)', 0x7C51A0)
    local getMatrices = ffi.cast('AksMatrix* (__cdecl*)(void*)', 0x7C5120)

    local function norm(x, y, z)
        local len = math.sqrt(x * x + y * y + z * z)
        if len < 0.0001 then return { 0, 0, 0 } end
        return { x / len, y / len, z / len }
    end

    function X.boneFrame(bone)
        local ped = ffi.cast('uint8_t*', getCharPointer(PLAYER_PED))
        local clump = ffi.cast('void**', ped + 0x18)[0]
        if clump == nil then return end
        local hierarchy = getHierarchy(clump)
        if hierarchy == nil then return end
        local index = getBoneIndex(hierarchy, PED_BONE[bone] or 3)
        if index < 0 then return end
        local m = getMatrices(hierarchy)[index]
        return { m.x, m.y, m.z }, { norm(m.rx, m.ry, m.rz), norm(m.ux, m.uy, m.uz), norm(m.ax, m.ay, m.az) }
    end

    local function toScreen(p)
        if not isPointOnScreen(p[1], p[2], p[3], 0) then return end
        local sx, sy = convert3DCoordsToScreen(p[1], p[2], p[3])
        return { x = sx / Z, y = sy / Z }
    end

    local function overlay(sw, sh)
        local front = (imgui.GetForegroundDrawList or imgui.GetOverlayDrawList)()
        local raw = imgui.GetIO().MousePos
        local m = { x = raw.x / Z, y = raw.y / Z }
        if G.tip then
            local lines, w = {}, 0
            for raw in G.tip:gmatch('[^\n]+') do
                for _, line in ipairs(wrap(raw, 260, 'small')) do
                    lines[#lines + 1] = line
                    w = math.max(w, measure(line, 'small'))
                end
            end
            local h = #lines * 18 + 12
            local x = math.min(m.x + 16, sw - w - 28)
            local y = m.y + 20 + h > sh and m.y - h - 8 or m.y + 20
            box(front, x, y, w + 20, h, C.sheet, 9)
            frame(front, x, y, w + 20, h, C.line2, 9)
            for i, line in ipairs(lines) do
                text(front, x + 10, y + 6 + (i - 1) * 18, line, i == 1 and C.text or C.mute, 'small')
            end
        end
        if G.toast and os.clock() < G.toastAt then
            local w = measure(G.toast) + 44
            local x, y = (sw - w) / 2, 16
            local p = G.anchor
            y = sh - 52
            if p then
                x = math.max(10, math.min(sw - w - 10, p.x + (p.w - w) / 2))
                y = p.y >= 52 and p.y - 44 or p.y + (p.h or 40) + 8
            end
            box(front, x, y, w, 36, C.gold, 18)
            center(front, x, y, w, 36, G.toast, C.ink, 'body')
        end
    end

    local function apply(img, p)
        local skin, slot = currentSkin(), slotOf(img)
        limit(p, autoPos(img, skin))
        manual[skin] = manual[skin] or {}
        manual[skin][img] = p
        dirty[skin .. '/' .. img] = { skin = skin, img = img }
        if active then emulate(slot, info(img), p) end
    end

    local function along(p, dir, k)
        return { p[1] + dir[1] * k, p[2] + dir[2] * k, p[3] + dir[3] * k }
    end

    local SPEEDS = { 0.02, 0.05, 0.1, 0.25, 0.5, 1, 2 }
    local function speedKey(k) return hudMode .. '_' .. k end
    local function speedOf(k) return SPEEDS[config.speed[speedKey(k)] or 6] end

    local function tag(dl, x, y, color, str)
        local w = measure(str, 'small')
        box(dl, x - 7, y - 3, w + 14, 22, C.glass, 11)
        text(dl, x, y, str, color, 'small')
    end

    local function spot(id, c, size, kind, color, on)
        local clicked, hover, down
        panel('##' .. id, c.x - size / 2, c.y - size / 2, size, size, function(dl, x, y)
            clicked, hover, down = hit(id, x, y, size, size)
            local mid = V2(c.x, c.y)
            dl:AddCircleFilled(mid, (size / 2 - 1) * Z, col(on and C.gold or C.glass), 32)
            dl:AddCircle(mid, (size / 2 - 1) * Z, col((hover or down) and color or C.line2), 32, ((hover or down) and 2 or 1) * Z)
            glyph(dl, kind, c.x, c.y, size * 0.48, on and C.ink or color)
        end)
        return clicked, hover, down
    end

    local function scaleAll(p, start, k)
        for i = 7, 9 do
            if p[i] ~= 0 then
                k = math.max(start[i] * SIZE_MIN / p[i], math.min(start[i] * SIZE_MAX / p[i], k))
            end
        end
        for i = 7, 9 do p[i] = p[i] * k end
    end

    local function closeHud(save)
        if not save and hudBefore then
            local b = hudBefore
            manual[b.skin] = manual[b.skin] or {}
            manual[b.skin][b.img] = b.pos
            if b.pos then
                dirty[b.skin .. '/' .. b.img] = { skin = b.skin, img = b.img }
            else
                dirty[b.skin .. '/' .. b.img] = nil
                removeFile(MANUAL .. '\\' .. b.skin .. '\\' .. b.img .. '.json')
            end
            if slotOf(b.img) then show(slotOf(b.img), b.img) end
        end
        saveManual()
        saveConfig()
        hud, drag, hudBefore = nil, nil, nil
        opened[0] = true
    end

    local function drawHud()
        local img = hud
        if not slotOf(img) or (hudBefore and hudBefore.skin ~= currentSkin()) then
            hud, drag = nil, nil
            opened[0] = true
            return
        end
        local skin, a = currentSkin(), info(img)
        local sw, sh = getScreenResolution()
        sw, sh = sw / Z, sh / Z
        local io_ = imgui.GetIO()
        local back = imgui.GetBackgroundDrawList()
        local shown = position(img, skin)
        local p = {}
        for i = 1, 9 do p[i] = shown[i] end
        local start, changed = autoPos(img, skin), false

        local bonePos, axes = X.boneFrame(a.bone)
        local centre, origin
        if bonePos then
            centre = { bonePos[1], bonePos[2], bonePos[3] }
            for k = 1, 3 do centre = along(centre, axes[k], p[k]) end
            origin = toScreen(centre)
        end

        local busy = false
        if origin then
            for k = 1, 3 do
                local tip = toScreen(along(centre, axes[k], 0.25))
                local vx, vy = 0, 0
                if tip then vx, vy = (tip.x - origin.x) * 4, (tip.y - origin.y) * 4 end
                local length = math.sqrt(vx * vx + vy * vy)
                local held = drag and drag.k == k
                if held then vx, vy, length = drag.vx, drag.vy, drag.length end
                if length > 40 then
                    local ux, uy = vx / length, vy / length
                    local reach = math.max(70, math.min(170, length * 0.45))
                    local point = { x = origin.x + ux * reach, y = origin.y + uy * reach }
                    back:AddLine(V2(origin.x, origin.y), V2(point.x, point.y), col(C.black, 0.5), (held and 6 or 5) * Z)
                    back:AddLine(V2(origin.x, origin.y), V2(point.x, point.y), col(AXIS[k]), (held and 3.5 or 2.5) * Z)
                    local kind = hudMode == 1 and 'move' or hudMode == 2 and 'rotate' or 'size'
                    local _, hover, down = spot('axis' .. k, point, 32, kind, AXIS[k], false)
                    if down then
                        busy = true
                        if not held then drag = { k = k, vx = vx, vy = vy, length = length } end
                        local dx, dy = io_.MouseDelta.x / Z, io_.MouseDelta.y / Z
                        if dx ~= 0 or dy ~= 0 then
                            local pixels = dx * ux + dy * uy
                            if hudMode == 1 then
                                p[k] = p[k] + pixels / length * speedOf(k)
                            elseif hudMode == 2 then
                                pixels = dx * -uy + dy * ux
                                p[k + 3] = p[k + 3] + pixels * 0.5 * speedOf(k)
                            else
                                p[k + 6] = p[k + 6] * (1 + pixels * 0.005 * speedOf(k))
                            end
                            changed = true
                        end
                        if hudMode == 2 then
                            back:AddLine(V2(point.x + uy * 45, point.y - ux * 45),
                                V2(point.x - uy * 45, point.y + ux * 45), col(AXIS[k]), 1.5 * Z)
                        end
                    end
                    if (hover or down) and io_.MouseWheel ~= 0 then
                        local n = (config.speed[speedKey(k)] or 6) + (io_.MouseWheel > 0 and 1 or -1)
                        config.speed[speedKey(k)] = math.max(1, math.min(#SPEEDS, n))
                    end
                    local i = (hudMode - 1) * 3 + k
                    local str = (hudMode == 2 and '%s %.1f   %d%%' or '%s %.3f   %d%%'):format(
                        ('XYZ'):sub(k, k), p[i], math.floor(speedOf(k) * 100 + 0.5))
                    tag(back, point.x + 24, point.y - 8, hover and C.text or AXIS[k], str)
                else
                    tag(back, origin.x + 24, origin.y - 90 + k * 24, AXIS[k],
                        ('XYZ'):sub(k, k) .. ': смотрит в камеру, поверни её')
                end
            end
            if hudMode == 3 then
                local _, hover, down = spot('all', origin, 32, 'size', C.gold, false)
                if down then
                    busy = true
                    local pixels = (io_.MouseDelta.x - io_.MouseDelta.y) / Z
                    if pixels ~= 0 then
                        scaleAll(p, start, 1 + pixels * 0.004)
                        changed = true
                    end
                end
                if hover then G.tip = 'Весь размер: вправо-вверх больше' end
            else
                back:AddCircleFilled(V2(origin.x, origin.y), 5 * Z, col(C.gold), 16)
            end
        end
        if not busy and not imgui.IsMouseDown(0) then drag = nil end
        if changed then apply(img, p) end

        local anchor = bonePos and toScreen(bonePos) or origin
        local bx = anchor and anchor.x or sw / 2
        local by = math.min(sh - 70, (anchor and anchor.y or sh / 2) + 180)
        bx = math.floor(math.max(130, math.min(sw - 130, bx)))
        box(back, bx - 118, by - 26, 236, 52, C.glass, 26)
        frame(back, bx - 118, by - 26, 236, 52, C.line, 26)
        local buttons = {
            { 'move', 'Двигать', C.text }, { 'rotate', 'Крутить', C.text }, { 'size', 'Размер', C.text },
            { 'check', 'Сохранить и выйти', C.green }, { 'close', 'Отменить изменения', C.red },
        }
        for i, b in ipairs(buttons) do
            local point = { x = bx + (i - 3) * 44, y = by }
            local clicked, hover = spot('hb' .. i, point, 38, b[1], b[3], hudMode == i)
            if hover then G.tip = b[2] end
            if clicked then
                if i <= 3 then hudMode, drag = i, nil else return closeHud(i == 4) end
            end
        end
        local help = origin and 'Тяни за кружок. Колесо над ним: скорость. ПКМ: камера'
            or 'Персонажа не видно, поверни камеру'
        local hw = measure(help, 'small')
        tag(back, math.max(12, math.floor(bx - hw / 2)), by + 36, C.mute, help)
    end

    do
        local function lines(dl, x, y, w, str, c, f)
            for _, line in ipairs(wrap(str, w, f)) do
                center(dl, x, y, w, 20, line, c, f)
                y = y + 20
            end
        end

        local function badge(dl, cx, cy, icon, color)
            dl:AddCircleFilled(V2(cx, cy), 30 * Z, col(color, 0.16), 40)
            glyph(dl, icon, cx, cy, 26, color)
        end

        function G.setupWindow(sw, sh)
            local loading = X.busy and X.dlKind == 'base'
            local done = not loading and X.hasBase()
            local ask = not loading and not done
            local w, h = 360, ask and 340 or 290
            local x, y = math.floor((sw - w) / 2), math.floor((sh - h) / 2)
            local err = not loading and not done and X.dlKind == 'base' and (X.dlError or X.msg.base)
            G.anchor = { x = x, y = y, w = w, h = h }
            panel('##setup', x, y, w, h, function(dl)
                glass(dl, x, y, w, h)
                if button(dl, 'setupclose', x + w - 40, y + 10, 30, 30, { icon = 'close', kind = 'clear', tip = 'Закрыть' }) then
                    opened[0] = false
                end
                local ix, iw, by = x + 24, w - 48, y + h - 62

                local icon, color, title, about = 'shirt', C.gold, 'Добро пожаловать в FitRoom',
                    'Для начала скачай базу аксессуаров и скинов'
                if done then icon, color, title, about = 'check', C.green, 'Всё готово', 'База загружена'
                elseif loading then title, about = 'Загружаю базу', 'Окно можно закрыть, загрузка продолжится'
                elseif err then icon, color, title, about = 'close', C.red, 'Не получилось', err end

                badge(dl, x + w / 2, y + 62, icon, color)
                center(dl, x, y + 106, w, 26, title, C.text, 'title')
                lines(dl, ix, y + 140, iw, about, C.mute, 'body')

                if ask and setSwitch(dl, 'setupauto', ix, y + 204, iw, 'Проверять обновления', 'При запуске и раз в 3 часа', config.autoCheck == true) then
                    config.autoCheck = not config.autoCheck
                    saveSettings()
                end

                if done then
                    if button(dl, 'setupopen', ix, by, iw, 42, { label = 'Завершить', kind = 'gold', font = 'bold', r = 21 }) then
                        G.setup, G.collapsed, G.a.open = false, false, 0
                    end
                elseif loading then
                    progressBar(dl, ix, by, iw)
                elseif err then
                    if button(dl, 'setupretry', ix, by, iw, 42, { label = 'Повторить', kind = 'gold', font = 'bold', r = 21 }) then
                        X.update()
                    end
                elseif button(dl, 'setupget', ix, by, iw, 42, { label = 'Скачать базу', kind = 'gold', font = 'bold', r = 21 }) then
                    if X.busy then X.notify('идёт проверка обновлений, нажми ещё раз') else X.update() end
                end
            end)
        end
    end

    local function shouldDraw() return opened[0] or hud ~= nil end

    local onFrame = imgui.OnFrame(shouldDraw, function(self)
        local right = isKeyDown(0x02)
        rotating = right and (rotating or not imgui.GetIO().WantCaptureMouse)
        self.HideCursor = rotating

        G.dt = imgui.GetIO().DeltaTime or 0.016
        G.tip = nil
        local zoom = zoomNow()
        Z = G.base * zoom
        imgui.GetIO().FontGlobalScale = zoom / 0.9
        theme()
        if icons_ok then icons.begin() end
        local sw, sh = getScreenResolution()
        sw, sh = math.floor(sw / Z), math.floor(sh / Z)
        G.tall = sh * zoom >= 1000
        if hud then
            G.fade, G.menu, G.anchor = 1, false, nil
            drawHud()
        elseif G.setup then
            G.fade, G.menu, G.anchor = anim('open', 1, 12), false, nil
            G.setupWindow(sw, sh)
        else
            G.fade = anim('open', 1, 12)
            clickAway()
            if G.collapsed then
                G.menu = false
                folded(sw, sh)
                if G.pin and G.panel then inspector(sw, sh) end
            else
                local x, y, w, h = panelRect(sw, sh)
                local layout = layoutNow()
                local slide = math.floor((1 - G.fade) * 50)
                if layout == 'bottom' then y = y + slide elseif layout == 'left' then x = x - slide else x = x + slide end
                G.panel = { x = x, y = y, w = w, h = h }
                G.anchor = G.panel
                panel('##main', x, y, w, h, mainPanel)
                if layout == layoutNow() then inspector(sw, sh) end
                if G.menu and tab == 1 then orderMenu(sw, sh) else G.menu = false end
            end
        end
        overlay(sw, sh)
    end)
    onFrame.LockPlayer = false

    do
        local pressed = false
        addEventHandler('onWindowMessage', function(msg, wparam)
            if wparam ~= 27 or (msg ~= 0x100 and msg ~= 0x101) then return end
            if msg == 0x100 then
                pressed = opened[0] and not sampIsChatInputActive() and not sampIsDialogActive()
                    and not isPauseMenuActive()
                if pressed then consumeWindowMessage(true, false) end
            elseif pressed then
                pressed = false
                consumeWindowMessage(true, false)
                opened[0] = false
                imgui.GetIO().KeysDown[27] = false
            end
        end)
    end

    openMenu = function()
        if hud then
            closeHud(true)
        else
            if not X.hasBase() then G.setup = true end
            G.a.open, G.collapsed, G.settings = 0, false, false
            G.menu, G.move, G.resize = false, nil, nil
            opened[0] = not opened[0]
        end
    end
end

function X.notify(msg)
    if X.toast and X.shown and X.shown() then X.toast(msg) else chat(msg) end
end

if imgui_ok then buildUI() end

function main()
    while not isSampAvailable() do wait(100) end
    if not imgui_ok then
        chat('нужна библиотека mimgui')
        print(imgui)
        return
    end
    load()
    if icons_ok then
        local ok, err = icons.init(ROOT .. '\\iconcache')
        if not ok then print('иконки: ' .. tostring(err)) end
    else
        print(icons)
        chat('иконки не загрузились, смотри moonloader.log')
    end
    sampRegisterChatCommand('frm', openMenu)
    chat(X.hasBase() and 'FitRoom запущен, открыть окно: /frm'
        or 'FitRoom запущен, база не скачана: введи /frm для загрузки')
    while not sampIsLocalPlayerSpawned() do wait(500) end
    wait(2000)
    for _, img in ipairs(config.worn or {}) do
        if acs[img] then wear(img) end
    end
    if config.skin then
        local own = getCharModel(PLAYER_PED)
        setSkin(config.skin)
        if own ~= config.skin then config.realSkin = own end
    end
    lua_thread.create(function()
        while true do
            wait(0)
            swapStep()
        end
    end)
    local skin = getCharModel(PLAYER_PED)
    local function stamp()
        local f = io.open(BASE .. '\\version.json', 'r')
        if not f then return end
        local t = f:read('*a')
        f:close()
        return t
    end
    local checked = os.clock()
    X.seenBase = stamp()
    local nextCheck = os.clock() + 5
    while true do
        wait(200)
        if os.clock() - checked > 3 then
            checked = os.clock()
            local now = stamp()
            if now and now ~= X.seenBase then
                X.seenBase = now
                reloadBase(true)
            end
        end
        if not X.hasBase() then nextCheck = os.clock() + 3 * 3600 end
        if config.autoCheck == true and os.clock() >= nextCheck and X.hasBase() then
            nextCheck = os.clock() + 3 * 3600
            X.autoCheck()
        end
        refresh()
        watchSkin()
        X.paintStep()
        X.floorStep()
        X.auraStep()
        X.seriesStep()
        X.colorStep()
        X.animStep()
        if not isKeyDown(0x01) then saveManual() end
        local now = getCharModel(PLAYER_PED)
        if now ~= skin then
            skin = now
            if active and now ~= swap.shown then
                wait(1000)
                showAll()
            end
        end
        if now ~= swap.shown then swap.shown = nil end
    end
end

function onScriptTerminate(script, quit)
    if script ~= thisScript() or not config then return end
    if icons_ok then pcall(icons.close, quit) end
    pcall(saveManual)
    pcall(X.restore)
    if not quit then
        pcall(X.animRestore)
        pcall(X.floorDelete)
        pcall(X.floorShowServer)
    end
    pcall(function()
        for slot in pairs(worn) do remove(slot) end
        if active then
            active = false
            for _, s in pairs(serverAtt) do send(s.sa, s.slot, s, s.pos) end
        end
        if (config.skin or swap.id) and config.realSkin then
            config.skin, swap.id = nil, nil
            sendSkin(config.realSkin)
        end
    end)
end
