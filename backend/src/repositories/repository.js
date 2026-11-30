class Repository {
  healthCheck() {
    throw new Error('Repository.healthCheck must be implemented');
  }

  createUser() {
    throw new Error('Repository.createUser must be implemented');
  }

  findUserByEmail() {
    throw new Error('Repository.findUserByEmail must be implemented');
  }

  findUserById() {
    throw new Error('Repository.findUserById must be implemented');
  }

  listUsers() {
    throw new Error('Repository.listUsers must be implemented');
  }

  updateUser() {
    throw new Error('Repository.updateUser must be implemented');
  }

  createVehicle() {
    throw new Error('Repository.createVehicle must be implemented');
  }

  findVehicleById() {
    throw new Error('Repository.findVehicleById must be implemented');
  }

  listVehicles() {
    throw new Error('Repository.listVehicles must be implemented');
  }

  listVehiclesByOwner() {
    throw new Error('Repository.listVehiclesByOwner must be implemented');
  }

  findVehicleByPlate() {
    throw new Error('Repository.findVehicleByPlate must be implemented');
  }

  updateVehicle() {
    throw new Error('Repository.updateVehicle must be implemented');
  }

  deleteVehicle() {
    throw new Error('Repository.deleteVehicle must be implemented');
  }

  getOrCreateQrToken() {
    throw new Error('Repository.getOrCreateQrToken must be implemented');
  }

  findQrTokenByVehicleId() {
    throw new Error('Repository.findQrTokenByVehicleId must be implemented');
  }

  createMessage() {
    throw new Error('Repository.createMessage must be implemented');
  }

  findMessageById() {
    throw new Error('Repository.findMessageById must be implemented');
  }

  listMessages() {
    throw new Error('Repository.listMessages must be implemented');
  }

  listMessagesByOwner() {
    throw new Error('Repository.listMessagesByOwner must be implemented');
  }

  listMessagesBySender() {
    throw new Error('Repository.listMessagesBySender must be implemented');
  }

  listMessagesByParticipant() {
    throw new Error('Repository.listMessagesByParticipant must be implemented');
  }

  listMessagesByVehicle() {
    throw new Error('Repository.listMessagesByVehicle must be implemented');
  }

  updateMessage() {
    throw new Error('Repository.updateMessage must be implemented');
  }

  createComplaint() {
    throw new Error('Repository.createComplaint must be implemented');
  }

  listComplaints() {
    throw new Error('Repository.listComplaints must be implemented');
  }

  listComplaintsByVehicle() {
    throw new Error('Repository.listComplaintsByVehicle must be implemented');
  }

  updateComplaint() {
    throw new Error('Repository.updateComplaint must be implemented');
  }

  createNotification() {
    throw new Error('Repository.createNotification must be implemented');
  }

  listNotifications() {
    throw new Error('Repository.listNotifications must be implemented');
  }

  markNotificationsRead() {
    throw new Error('Repository.markNotificationsRead must be implemented');
  }

  countUsers() {
    throw new Error('Repository.countUsers must be implemented');
  }

  countVehicles() {
    throw new Error('Repository.countVehicles must be implemented');
  }

  countMessages() {
    throw new Error('Repository.countMessages must be implemented');
  }

  countPendingComplaints() {
    throw new Error('Repository.countPendingComplaints must be implemented');
  }
}

module.exports = { Repository };
