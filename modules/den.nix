{inputs, ...}: {
  # This makes den.* available
  imports = [inputs.den.flakeModule];

  # Aspects are in aspects/
  # All hosts related configuration are in hosts/ (but can also be aspects)
}
