include "root" { path = find_in_parent_folders("root.hcl") }
include "device" { path = find_in_parent_folders("device.hcl") }

dependencies {
  paths = [find_in_parent_folders("mikrotik/router-rb5009")]
}
