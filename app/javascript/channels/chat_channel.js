import consumer from "./consumer"

class ChatSystem {
  constructor(bookingId, currentUserType, currentUserId) {
    this.bookingId = bookingId;
    this.currentUserType = currentUserType;
    this.currentUserId = currentUserId;
    this.typingTimeout = null;
    this.isTyping = false;
    
    this.initializeChannel();
    this.bindEvents();
  }

  initializeChannel() {
    this.subscription = consumer.subscriptions.create(
      { 
        channel: "ChatChannel",
        booking_id: this.bookingId 
      },
      {
        connected: () => {
          console.log("Connected to chat");
          this.updateConnectionStatus('connected');
        },

        disconnected: () => {
          console.log("Disconnected from chat");
          this.updateConnectionStatus('disconnected');
        },

        received: (data) => {
          this.handleMessage(data);
        }
      }
    );
  }

  bindEvents() {
    // Message form submission
    const messageForm = document.getElementById('chat-message-form');
    const messageInput = document.getElementById('message-input');
    const sendButton = document.getElementById('send-button');

    if (messageForm && messageInput) {
      messageForm.addEventListener('submit', (e) => {
        e.preventDefault();
        this.sendMessage();
      });

      messageInput.addEventListener('keydown', (e) => {
        if (e.key === 'Enter' && !e.shiftKey) {
          e.preventDefault();
          this.sendMessage();
        }
      });

      messageInput.addEventListener('input', () => {
        this.handleTyping();
      });
    }

    // Mark messages as read when chat is focused
    document.addEventListener('visibilitychange', () => {
      if (!document.hidden) {
        this.markVisibleMessagesAsRead();
      }
    });
  }

  sendMessage() {
    const messageInput = document.getElementById('message-input');
    const message = messageInput.value.trim();
    
    if (message) {
      this.subscription.perform('speak', {
        message: message,
        user_id: this.currentUserType === 'customer' ? this.currentUserId : null,
        service_provider_id: this.currentUserType === 'hairstylist' ? this.currentUserId : null
      });
      
      messageInput.value = '';
      this.stopTyping();
    }
  }

  handleMessage(data) {
    switch (data.type) {
      case 'typing':
        this.showTypingIndicator(data);
        break;
      case 'user_status':
        this.updateUserStatus(data);
        break;
      case 'messages_read':
        this.markMessagesAsRead(data.message_ids);
        break;
      case 'message_flagged':
        this.highlightFlaggedMessage(data.message_id);
        break;
      case 'admin_joined':
        this.showAdminNotification('Admin monitoring started');
        break;
      case 'admin_left':
        this.showAdminNotification('Admin monitoring ended');
        break;
      default:
        if (data.message) {
          this.displayMessage(data);
        }
    }
  }

  displayMessage(data) {
    const chatMessages = document.getElementById('chat-messages');
    if (!chatMessages) return;

    const messageElement = this.createMessageElement(data);
    chatMessages.appendChild(messageElement);
    
    // Auto-scroll to bottom
    chatMessages.scrollTop = chatMessages.scrollHeight;
    
    // Play notification sound for new messages from others
    if (data.sender_type !== this.currentUserType) {
      this.playNotificationSound();
    }

    // Auto-mark as read if chat is visible
    if (!document.hidden) {
      setTimeout(() => this.markMessageAsRead(data.id), 1000);
    }
  }

  createMessageElement(data) {
    const messageDiv = document.createElement('div');
    messageDiv.className = `chat ${data.sender_type === this.currentUserType ? 'chat-end' : 'chat-start'}`;
    messageDiv.setAttribute('data-message-id', data.id);
    
    if (data.admin_flagged) {
      messageDiv.classList.add('flagged-message');
    }

    const isOwnMessage = data.sender_type === this.currentUserType;
    const bubbleClass = isOwnMessage ? 'chat-bubble-primary' : 'chat-bubble-secondary';
    
    messageDiv.innerHTML = `
      <div class="chat-image avatar">
        <div class="w-10 rounded-full bg-neutral text-neutral-content flex items-center justify-center">
          ${this.getAvatarIcon(data.sender_type)}
        </div>
      </div>
      <div class="chat-header">
        ${data.sender_name}
        <time class="text-xs opacity-50 ml-1">${data.created_at}</time>
        ${data.admin_flagged ? '<span class="badge badge-warning badge-xs ml-1">Flagged</span>' : ''}
      </div>
      <div class="chat-bubble ${bubbleClass}">
        ${this.formatMessage(data.message)}
      </div>
    `;

    return messageDiv;
  }

  getAvatarIcon(senderType) {
    switch (senderType) {
      case 'customer':
        return '👤';
      case 'hairstylist':
        return '✂️';
      case 'admin':
        return '👨‍💼';
      default:
        return '💬';
    }
  }

  formatMessage(message) {
    // Basic HTML escaping and URL detection
    return message
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#x27;')
      .replace(/(https?:\/\/[^\s]+)/g, '<a href="$1" target="_blank" class="link">$1</a>')
      .replace(/\n/g, '<br>');
  }

  handleTyping() {
    if (!this.isTyping) {
      this.isTyping = true;
      this.subscription.perform('typing', { typing: true });
    }

    clearTimeout(this.typingTimeout);
    this.typingTimeout = setTimeout(() => {
      this.stopTyping();
    }, 2000);
  }

  stopTyping() {
    if (this.isTyping) {
      this.isTyping = false;
      this.subscription.perform('typing', { typing: false });
    }
    clearTimeout(this.typingTimeout);
  }

  showTypingIndicator(data) {
    if (data.sender_type === this.currentUserType) return;

    const typingArea = document.getElementById('typing-indicator');
    if (!typingArea) return;

    if (data.is_typing) {
      typingArea.innerHTML = `
        <div class="flex items-center space-x-2 text-sm text-gray-500">
          <div class="flex space-x-1">
            <div class="w-2 h-2 bg-gray-400 rounded-full animate-bounce"></div>
            <div class="w-2 h-2 bg-gray-400 rounded-full animate-bounce" style="animation-delay: 0.1s"></div>
            <div class="w-2 h-2 bg-gray-400 rounded-full animate-bounce" style="animation-delay: 0.2s"></div>
          </div>
          <span>${data.sender_name} is typing...</span>
        </div>
      `;
    } else {
      typingArea.innerHTML = '';
    }
  }

  updateUserStatus(data) {
    const statusElement = document.querySelector(`[data-user-type="${data.sender_type}"] .status-indicator`);
    if (statusElement) {
      statusElement.className = `status-indicator ${data.status === 'online' ? 'online' : 'offline'}`;
    }
  }

  markVisibleMessagesAsRead() {
    const unreadMessages = document.querySelectorAll('.chat[data-message-id]:not(.read)');
    const messageIds = Array.from(unreadMessages).map(el => el.getAttribute('data-message-id'));
    
    if (messageIds.length > 0) {
      this.subscription.perform('mark_as_read', { message_ids: messageIds });
    }
  }

  markMessageAsRead(messageId) {
    this.subscription.perform('mark_as_read', { message_ids: [messageId] });
  }

  markMessagesAsRead(messageIds) {
    messageIds.forEach(id => {
      const messageElement = document.querySelector(`[data-message-id="${id}"]`);
      if (messageElement) {
        messageElement.classList.add('read');
      }
    });
  }

  highlightFlaggedMessage(messageId) {
    const messageElement = document.querySelector(`[data-message-id="${messageId}"]`);
    if (messageElement) {
      messageElement.classList.add('flagged-message');
      const header = messageElement.querySelector('.chat-header');
      if (header && !header.querySelector('.badge-warning')) {
        header.insertAdjacentHTML('beforeend', '<span class="badge badge-warning badge-xs ml-1">Flagged</span>');
      }
    }
  }

  showAdminNotification(message) {
    const chatMessages = document.getElementById('chat-messages');
    if (!chatMessages) return;

    const notificationDiv = document.createElement('div');
    notificationDiv.className = 'flex justify-center my-4';
    notificationDiv.innerHTML = `
      <div class="bg-info text-info-content px-4 py-2 rounded-full text-sm">
        ${message}
      </div>
    `;
    
    chatMessages.appendChild(notificationDiv);
    chatMessages.scrollTop = chatMessages.scrollHeight;
  }

  updateConnectionStatus(status) {
    const statusElement = document.getElementById('connection-status');
    if (statusElement) {
      statusElement.className = `connection-status ${status}`;
      statusElement.textContent = status === 'connected' ? 'Connected' : 'Reconnecting...';
    }
  }

  playNotificationSound() {
    // Create a subtle notification sound
    const audioContext = new (window.AudioContext || window.webkitAudioContext)();
    const oscillator = audioContext.createOscillator();
    const gainNode = audioContext.createGain();
    
    oscillator.connect(gainNode);
    gainNode.connect(audioContext.destination);
    
    oscillator.frequency.value = 800;
    gainNode.gain.setValueAtTime(0.1, audioContext.currentTime);
    gainNode.gain.exponentialRampToValueAtTime(0.01, audioContext.currentTime + 0.1);
    
    oscillator.start(audioContext.currentTime);
    oscillator.stop(audioContext.currentTime + 0.1);
  }

  // Public methods for external control
  disconnect() {
    if (this.subscription) {
      this.subscription.unsubscribe();
    }
  }

  reconnect() {
    this.disconnect();
    this.initializeChannel();
  }
}

// Export for global use
window.ChatSystem = ChatSystem;

export default ChatSystem;