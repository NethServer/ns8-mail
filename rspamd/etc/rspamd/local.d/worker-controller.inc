# The controller is accessible from localhost only
bind_socket = "127.0.0.1:11334";
secure_ip = [];
password = "{= env.adminpwhash =}";
enable_password = "{= env.adminpwhash =}";
