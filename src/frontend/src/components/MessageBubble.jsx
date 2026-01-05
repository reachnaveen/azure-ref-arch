import React from 'react';

const MessageBubble = ({ role, content }) => {
    const isUser = role === 'user';

    return (
        <div className={`message-container ${isUser ? 'user' : 'assistant'}`}>
            <div className="avatar">
                {isUser ? '👤' : '🤖'}
            </div>
            <div className="message-bubble">
                {content}
            </div>
        </div>
    );
};

export default MessageBubble;
