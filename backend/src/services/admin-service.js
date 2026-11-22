const { notFound } = require('../utils/errors');
const { publicUser } = require('./auth-service');
const { privateVehicle } = require('./vehicle-service');
const { visibleMessage } = require('./communication-service');

class AdminService {
  constructor(repository) {
    this.repository = repository;
  }

  async dashboard() {
    const [users, vehicles, messages, pendingComplaints] = await Promise.all([
      this.repository.countUsers(),
      this.repository.countVehicles(),
      this.repository.countMessages(),
      this.repository.countPendingComplaints(),
    ]);
    return {
      users,
      vehicles,
      messages,
      pendingComplaints,
    };
  }

  async users() {
    return (await this.repository.listUsers()).map(publicUser);
  }

  async vehicles() {
    return (await this.repository.listVehicles()).map(privateVehicle);
  }

  async messages() {
    return (await this.repository.listMessages())
      .sort((a, b) => b.createdAt.localeCompare(a.createdAt))
      .map(visibleMessage);
  }

  async complaints() {
    return (await this.repository.listComplaints())
      .sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  }

  async updateComplaint(id, status) {
    const complaint = (await this.repository.listComplaints()).find((item) => item.id === id);
    if (!complaint) throw notFound('Complaint was not found');
    return this.repository.updateComplaint(id, { status });
  }
}

module.exports = { AdminService };
