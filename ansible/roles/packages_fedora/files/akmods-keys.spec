# The signing key of this computer as a package. rpm-ostree builds kernel modules
# where the files of /etc are not visible, but those of packages are.
Name:       akmods-keys
Version:    1
Release:    1
Summary:    Module signing key of this computer
License:    LicenseRef-Not-Copyrightable
BuildArch:  noarch
Requires:   akmods

%description
%{summary}.

%install
install -D -m 0644 -t %{buildroot}%{_sysconfdir}/pki/akmods-keys/certs /etc/pki/akmods/certs/public_key.der
install -D -m 0640 -t %{buildroot}%{_sysconfdir}/pki/akmods-keys/private /etc/pki/akmods/private/private_key.priv
mkdir -p %{buildroot}%{_sysconfdir}/rpm
cat > %{buildroot}%{_sysconfdir}/rpm/macros.kmodtool <<'EOF'
%%_kmodtool_signmodules_pubkey %{_sysconfdir}/pki/akmods-keys/certs/public_key.der
%%_kmodtool_signmodules_privkey %{_sysconfdir}/pki/akmods-keys/private/private_key.priv
EOF

%files
%{_sysconfdir}/pki/akmods-keys/certs
%dir %attr(0750,root,akmods) %{_sysconfdir}/pki/akmods-keys/private
%attr(0640,root,akmods) %{_sysconfdir}/pki/akmods-keys/private/private_key.priv
%{_sysconfdir}/rpm/macros.kmodtool
