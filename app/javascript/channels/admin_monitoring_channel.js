import consumer from "./consumer"

class AdminMonitoringSystem {
  constructor() {
    this.activeChats = new Map();
    this.flaggedMessages = new Map();
    
    this.initializeChannel();
    this.bindEvents();
  }

  initializeChannel() {
    this.subscription = consumer.subscriptions.create("AdminMonitoringChannel", {
      connected: () => {
        console.log("Connected to admin monitoring");
        this.updateConnectionStatus('connected');
      },

      disconnected: () => {
        console.log("Disconnected from admin monitoring");
        this.updateConnectionStatus('disconnected');
      },

      received: (data) => {
        this.handleData(data);
      }
    });
  }

  bindEvents() {
    // Chat monitoring controls
    document.addEventListener('click', (e) => {
      if (e.target.matches('.join-chat-btn')) {
        const bookingId = e.target.getAttribute('data-booking-id');
        this.joinChat(bookingId);
      }

      if (e.target.matches('.leave-chat-btn')) {
        const bookingId = e.target.getAttribute('data-booking-id');
        this.leaveChat(bookingId);
      }

      if (e.target.matches('.flag-message-btn')) {
        const messageId = e.target.getAttribute('data-message-id');
        this.showFlagModal(messageId);
      }

      if (e.target.matches('.unflag-message-btn')) {
        const messageId = e.target.getAttribute('data-message-id');
        this.unflagMessage(messageId);
      }

      if (e.target.matches('.view-chat-btn')) {
        const bookingId = e.target.getAttribute('data-booking-id');
        this.viewChatHistory(bookingId);
      }
    });

    // Admin message form
    const adminMessageForm = document.getElementById('admin-message-form');
    if (adminMessageForm) {
      adminMessageForm.addEventListener('submit', (e) => {
        e.preventDefault();
        this.sendAdminMessage();
      });
    }

    // Flag message modal
    const flagForm = document.getElementById('flag-message-form');
    if (flagForm) {
      flagForm.addEventListener('submit', (e) => {
        e.preventDefault();
        this.flagMessage();
      });
    }

    // Auto-refresh dashboard
    setInterval(() => {
      this.refreshDashboard();
    }, 30000); // Refresh every 30 seconds
  }

  handleData(data) {
    switch (data.type) {
      case 'initial_data':
        this.updateDashboard(data);
        break;
      case 'new_message':
        this.handleNewMessage(data);
        break;
      case 'message_flagged':
        this.handleMessageFlagged(data);
        break;
      case 'chat_history':
        this.displayChatHistory(data);
        break;
      case 'flagged_message':
        this.handleFlaggedAlert(data);
        break;
      default:
        console.log('Unknown data type:', data.type);
    }
  }

  updateDashboard(data) {
    this.updateActiveChatsList(data.active_chats);
    this.updateFlaggedMessagesList(data.flagged_messages);
    this.updateStats(data.active_chats, data.flagged_messages);
  }

  updateActiveChatsList(chats) {
    const activeChatsContainer = document.getElementById('active-chats-list');
    if (!activeChatsContainer) return;

    activeChatsContainer.innerHTML = chats.map(chat => `
      <div class="card bg-base-100 shadow-sm border" data-booking-id="${chat.id}">
        <div class="card-body p-4">
          <div class="flex justify-between items-start">
            <div>
              <h3 class="font-semibold">${chat.reference}</h3>
              <p class="text-sm text-gray-600">${chat.customer} ↔ ${chat.hairstylist}</p>
              <p class="text-xs text-gray-500">Last message: ${this.formatTime(chat.last_message_at)}</p>
            </div>
            <div class="flex flex-col items-end space-y-1">
              ${chat.unread_count > 0 ? `<span class="badge badge-primary badge-sm">${chat.unread_count}</span>` : ''}
              ${chat.flagged_count > 0 ? `<span class="badge badge-warning badge-sm">${chat.flagged_count} flagged</span>` : ''}
            </div>
          </div>
          <div class="card-actions justify-end mt-2">
            <button class="btn btn-sm btn-outline view-chat-btn" data-booking-id="${chat.id}">
              View Chat
            </button>
            <button class="btn btn-sm btn-primary join-chat-btn" data-booking-id="${chat.id}">
              Monitor
            </button>
          </div>
        </div>
      </div>
    `).join('');

    // Update active chats count
    document.getElementById('active-chats-count').textContent = chats.length;
  }

  updateFlaggedMessagesList(messages) {
    const flaggedContainer = document.getElementById('flagged-messages-list');
    if (!flaggedContainer) return;

    flaggedContainer.innerHTML = messages.map(msg => `
      <div class="alert alert-warning mb-2" data-message-id="${msg.id}">
        <div class="flex-1">
          <h4 class="font-semibold">${msg.booking_reference}</h4>
          <p class="text-sm">${msg.sender_name}: "${msg.message.substring(0, 100)}${msg.message.length > 100 ? '...' : ''}"</p>
          <p class="text-xs opacity-75">${this.formatTime(msg.created_at)}</p>
          ${msg.admin_notes ? `<p class="text-xs mt-1"><strong>Notes:</strong> ${msg.admin_notes}</p>` : ''}
        </div>
        <div class="flex-none">
          <button class="btn btn-sm btn-outline view-chat-btn" data-booking-id="${msg.booking_id}">
            View
          </button>
          <button class="btn btn-sm btn-success unflag-message-btn" data-message-id="${msg.id}">
            Resolve
          </button>
        </div>
      </div>
    `).join('');

    // Update flagged messages count
    document.getElementById('flagged-messages-count').textContent = messages.length;
  }

  updateStats(chats, messages) {
    const totalChats = chats.length;
    const totalFlagged = messages.length;
    const activeNow = chats.filter(chat => {
      const lastMessage = new Date(chat.last_message_at);
      const hourAgo = new Date(Date.now() - 60 * 60 * 1000);
      return lastMessage > hourAgo;
    }).length;

    document.getElementById('total-chats-stat').textContent = totalChats;
    document.getElementById('active-now-stat').textContent = activeNow;
    document.getElementById('flagged-total-stat').textContent = totalFlagged;
  }

  handleNewMessage(data) {
    // Update chat list if needed
    const chatCard = document.querySelector(`[data-booking-id="${data.booking_id}"]`);
    if (chatCard) {
      // Update last message time and unread count
      const lastMessageEl = chatCard.querySelector('.text-xs.text-gray-500');
      if (lastMessageEl) {
        lastMessageEl.textContent = `Last message: ${this.formatTime(data.created_at)}`;
      }
    }

    // Show desktop notification for urgent messages
    if (data.requires_attention) {
      this.showDesktopNotification('Urgent Message', `${data.sender_name} in ${data.booking_reference}`);
    }

    // Flash notification in UI
    this.showFlashNotification(`New message in ${data.booking_reference}`, 'info');
  }

  handleMessageFlagged(data) {
    this.showFlashNotification(`Message flagged in booking ${data.booking_id}`, 'warning');
    this.refreshDashboard();
  }

  handleFlaggedAlert(data) {
    this.showFlashNotification(`Auto-flagged message in booking ${data.booking_id}`, 'error');
    
    // Play alert sound
    this.playAlertSound();
  }

  joinChat(bookingId) {
    this.subscription.perform('join_chat', { booking_id: bookingId });
    
    // Update button state
    const button = document.querySelector(`.join-chat-btn[data-booking-id="${bookingId}"]`);
    if (button) {
      button.textContent = 'Monitoring...';
      button.className = 'btn btn-sm btn-success';
      button.disabled = true;
    }

    this.showFlashNotification('Joined chat monitoring', 'success');
  }

  leaveChat(bookingId) {
    this.subscription.perform('leave_chat', { booking_id: bookingId });
    
    // Update button state
    const button = document.querySelector(`[data-booking-id="${bookingId}"] .btn-success`);
    if (button) {
      button.textContent = 'Monitor';
      button.className = 'btn btn-sm btn-primary join-chat-btn';
      button.disabled = false;
    }

    this.showFlashNotification('Left chat monitoring', 'info');
  }

  viewChatHistory(bookingId) {
    this.subscription.perform('get_chat_history', { booking_id: bookingId });
  }

  displayChatHistory(data) {
    const modal = document.getElementById('chat-history-modal');
    const chatContainer = document.getElementById('chat-history-container');
    
    if (!modal || !chatContainer) return;

    chatContainer.innerHTML = data.messages.map(msg => `
      <div class="chat ${msg.sender_type === 'admin' ? 'chat-end' : 'chat-start'} ${msg.admin_flagged ? 'flagged' : ''}">
        <div class="chat-image avatar">
          <div class="w-8 rounded-full bg-neutral text-neutral-content flex items-center justify-center text-xs">
            ${this.getAvatarIcon(msg.sender_type)}
          </div>
        </div>
        <div class="chat-header text-xs">
          ${msg.sender_name}
          <time class="text-xs opacity-50 ml-1">${msg.created_at}</time>
          ${msg.admin_flagged ? '<span class="badge badge-warning badge-xs ml-1">Flagged</span>' : ''}
          ${msg.read_at ? '<span class="badge badge-success badge-xs ml-1">Read</span>' : ''}
        </div>
        <div class="chat-bubble ${msg.sender_type === 'admin' ? 'chat-bubble-accent' : 'chat-bubble-primary'} text-sm">
          ${msg.message}
          ${msg.admin_notes ? `<div class="text-xs mt-1 opacity-75"><strong>Admin Notes:</strong> ${msg.admin_notes}</div>` : ''}
        </div>
        <div class="chat-footer text-xs space-x-2">
          ${!msg.admin_flagged ? `<button class="link flag-message-btn" data-message-id="${msg.id}">Flag</button>` : ''}
          ${msg.admin_flagged ? `<button class="link unflag-message-btn" data-message-id="${msg.id}">Unflag</button>` : ''}
        </div>
      </div>
    `).join('');

    // Show modal
    modal.showModal();
  }

  showFlagModal(messageId) {
    const modal = document.getElementById('flag-message-modal');
    const form = document.getElementById('flag-message-form');
    
    if (modal && form) {
      form.setAttribute('data-message-id', messageId);
      modal.showModal();
    }
  }

  flagMessage() {
    const form = document.getElementById('flag-message-form');
    const messageId = form.getAttribute('data-message-id');
    const notes = document.getElementById('flag-notes').value;

    this.subscription.perform('flag_message', {
      message_id: messageId,
      notes: notes
    });

    // Close modal and reset form
    document.getElementById('flag-message-modal').close();
    form.reset();
    
    this.showFlashNotification('Message flagged successfully', 'success');
  }

  unflagMessage(messageId) {
    this.subscription.perform('unflag_message', { message_id: messageId });
    this.showFlashNotification('Message unflagged', 'success');
  }

  sendAdminMessage() {
    const form = document.getElementById('admin-message-form');
    const bookingId = document.getElementById('admin-booking-id').value;
    const message = document.getElementById('admin-message').value;

    if (bookingId && message) {
      this.subscription.perform('send_admin_message', {
        booking_id: bookingId,
        message: message
      });

      form.reset();
      this.showFlashNotification('Admin message sent', 'success');
    }
  }

  refreshDashboard() {
    // This will trigger the subscription to send updated data
    location.reload();
  }

  // Utility methods
  formatTime(timeString) {
    const date = new Date(timeString);
    const now = new Date();
    const diffMs = now - date;
    const diffMins = Math.floor(diffMs / 60000);
    const diffHours = Math.floor(diffMins / 60);
    const diffDays = Math.floor(diffHours / 24);

    if (diffMins < 1) return 'Just now';
    if (diffMins < 60) return `${diffMins}m ago`;
    if (diffHours < 24) return `${diffHours}h ago`;
    if (diffDays < 7) return `${diffDays}d ago`;
    
    return date.toLocaleDateString();
  }

  getAvatarIcon(senderType) {
    switch (senderType) {
      case 'customer': return '👤';
      case 'hairstylist': return '✂️';
      case 'admin': return '👨‍💼';
      default: return '💬';
    }
  }

  showFlashNotification(message, type = 'info') {
    const notification = document.createElement('div');
    notification.className = `alert alert-${type} fixed top-4 right-4 w-80 z-50 shadow-lg`;
    notification.innerHTML = `
      <span>${message}</span>
      <button class="btn btn-sm btn-ghost" onclick="this.parentElement.remove()">✕</button>
    `;
    
    document.body.appendChild(notification);
    
    setTimeout(() => {
      notification.remove();
    }, 5000);
  }

  showDesktopNotification(title, body) {
    if ('Notification' in window && Notification.permission === 'granted') {
      new Notification(title, { body, icon: '/icon.png' });
    }
  }

  playAlertSound() {
    const audioContext = new (window.AudioContext || window.webkitAudioContext)();
    const oscillator = audioContext.createOscillator();
    const gainNode = audioContext.createGain();
    
    oscillator.connect(gainNode);
    gainNode.connect(audioContext.destination);
    
    oscillator.frequency.value = 1000;
    gainNode.gain.setValueAtTime(0.2, audioContext.currentTime);
    gainNode.gain.exponentialRampToValueAtTime(0.01, audioContext.currentTime + 0.3);
    
    oscillator.start(audioContext.currentTime);
    oscillator.stop(audioContext.currentTime + 0.3);
  }

  updateConnectionStatus(status) {
    const statusElement = document.getElementById('monitoring-connection-status');
    if (statusElement) {
      statusElement.className = `badge ${status === 'connected' ? 'badge-success' : 'badge-error'}`;
      statusElement.textContent = status === 'connected' ? 'Connected' : 'Disconnected';
    }
  }

  // Request notification permission on load
  requestNotificationPermission() {
    if ('Notification' in window && Notification.permission === 'default') {
      Notification.requestPermission();
    }
  }
}

// Initialize when DOM is loaded
document.addEventListener('DOMContentLoaded', () => {
  if (document.body.classList.contains('admin-monitoring')) {
    window.adminMonitoring = new AdminMonitoringSystem();
    window.adminMonitoring.requestNotificationPermission();
  }
});

export default AdminMonitoringSystem;