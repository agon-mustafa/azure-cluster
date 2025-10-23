inventory.ini acts like a directory of your infrastructure — it lists all the target systems and groups them logically (e.g., web servers, database servers, etc.).

so inventory.ini basically acts as a way to group objects like worker nodes at one place and master nodes at one place and helps ansible identify which is which 
nventory.ini tells Ansible:
	•	Which machines exist (hosts).
	•	How they’re grouped (e.g., masters, workers, and a parent k8s_cluster).
	•	How to connect (user, key, python path).

site.yml is usually an Ansible playbook (a set of tasks/roles). You might use it to install and configure RKE2, but it’s not the RKE2 cluster config itself.

site.yml is the cherry on top that tells Ansible what to run, where, and in what order, with the role providing the reusable RKE2 logic.
so the cluster is build on automation by ansible based on the role provided right?
Exactly.

Your playbook uses Ansible to automate building the RKE2 cluster, and the lablabs.rke2 role contains the steps. In practice:
	1.	Inventory (k8s_cluster group) tells Ansible which nodes to touch.
	2.	pre_tasks harden prerequisites (e.g., swap off).
	3.	Role vars say how each node should behave:
	•	servers: rke2_role: server
	•	agents: rke2_role: agent, rke2_server_url: https://<server-ip>:9345
	•	shared: rke2_token, rke2_version, optional CIDRs, TLS SANs, etc.
	4.	The role:
	•	installs RKE2,
	•	writes /etc/rancher/rke2/config.yaml,
	•	enables/starts rke2-server / rke2-agent,
	•	agents join the server using server_url + token.

cloud-init eshte basically ni user-data shell scirpt it runs when vm is booted it runs only once at first boot


ANSIBLE GALAXY ESHTE PACKAGE MANAGER PER ME I INSTALU ROLE APO COLLECTIONS DIQKA SI NPM BREW OSE QASHTU
Exactly. It’s like a package manager for Ansible content (roles & collections), similar to npm or brew—but for automation code, not system packages.

aNSIBLE PLAYBOOK
ansible-playbook ≈ kubectl apply (run the changes).