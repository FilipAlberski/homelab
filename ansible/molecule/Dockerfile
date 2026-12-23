# Rocky Linux 10 with systemd and firewalld, close to the VM image.
FROM quay.io/rockylinux/rockylinux:10.3.20261112.0@sha256:d24beedc58f79b9e0e9289fedaa4fcbcbe692b1438883a86f177fd7c51053ca8

# These units would change the kernel or devices of the Docker host.
RUN dnf -y install systemd firewalld python3-firewall policycoreutils iproute hostname openssl sudo \
  && dnf clean all \
  && systemctl enable firewalld \
  && systemctl mask systemd-udevd.service systemd-udev-trigger.service systemd-sysctl.service \
    systemd-modules-load.service systemd-firstboot.service console-getty.service getty.target

STOPSIGNAL SIGRTMIN+3
CMD ["/usr/sbin/init"]
