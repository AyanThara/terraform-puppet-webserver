# Puppet manifest for configuring Nginx inside a Debian 12 container without systemd

# 1. Ensure Nginx is installed
package { 'nginx':
  ensure => installed,
}

# 2. Create /var/www/project and copy website files from /opt/website
file { '/var/www/project':
  ensure  => directory,
  source  => '/opt/website',
  recurse => true,
  purge   => true,
  owner   => 'www-data',
  group   => 'www-data',
  mode    => 'u+rwX,go+rX,go-w',
  require => Package['nginx'],
}

# 3. Deploy the Nginx configuration from /opt/puppet/files/nginx.conf
file { '/etc/nginx/nginx.conf':
  ensure  => file,
  source  => '/opt/puppet/files/nginx.conf',
  owner   => 'root',
  group   => 'root',
  mode    => '0644',
  require => Package['nginx'],
  notify  => Service['nginx'],
}

# 4. Manage Nginx service without relying on systemd
service { 'nginx':
  ensure    => running,
  provider  => 'base',
  hasstatus => true,
  status    => '/etc/init.d/nginx status',
  start     => '/etc/init.d/nginx start',
  stop      => '/etc/init.d/nginx stop',
  restart   => '/etc/init.d/nginx restart',
  require   => [
    Package['nginx'],
    File['/var/www/project'],
    File['/etc/nginx/nginx.conf'],
  ],
}
