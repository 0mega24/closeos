-- fs: the disks of this machine (HDD, RAID, floppy in a disk drive) and copying files between them.
-- A floppy put in a disk drive comes as a "component_added" signal of type "filesystem".
local fs = {}

-- Filesystems without the tmpfs, sorted by address:
-- {proxy, address, label, total, used, readonly, boot (true for the boot disk)}.
function fs.disks()
  local out = {}
  for addr in component.list("filesystem", true) do
    if addr ~= computer.tmpAddress() then
      local p = component.proxy(addr)
      out[#out + 1] = { proxy = p, address = addr, label = p.getLabel(), total = p.spaceTotal(),
        used = p.spaceUsed(), readonly = p.isReadOnly(), boot = boot ~= nil and addr == boot.address }
    end
  end
  table.sort(out, function(a, b) return a.address < b.address end)
  return out
end

-- Writes data to path on disk, and makes the folders that are missing.
function fs.write(disk, path, data)
  local dir = path:match("^(.+)/[^/]*$")
  if dir then disk.makeDirectory(dir) end
  local h = assert(disk.open(path, "w"))
  disk.write(h, data)
  disk.close(h)
end

-- Copies the files in folder from (ends in "/") on disk a to folder to on disk b, with subfolders.
-- keep(path): when true and the file is there already on b, it stays as it is.
function fs.copy(a, from, b, to, keep)
  for _, name in ipairs(a.list(from) or {}) do
    local src, dst = from .. name, to .. name
    if name:sub(-1) == "/" then
      fs.copy(a, src, b, dst, keep)
    elseif not (keep and keep(dst) and b.exists(dst)) then
      fs.write(b, dst, assert(readfile(src, a)))
      sleep(0) -- a big copy must not run past OC's limit without a yield
    end
  end
end

return fs
